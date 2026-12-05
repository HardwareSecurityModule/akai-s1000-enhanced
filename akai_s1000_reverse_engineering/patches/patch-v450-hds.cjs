const { spawnSync } = require('node:child_process')
const { createHash } = require('node:crypto')
const { mkdtempSync, readFileSync, rmSync, rmdirSync, writeFileSync } = require('node:fs')
const { tmpdir } = require('node:os')
const { join } = require('node:path')
const { installMidiHooks } = require('./v440-midi-hooks.cjs')

const blockSize = 0x2000
const rootDirectory = 0xca
const fatOffset = 0x70a
const stockVersion = 0x0428
const patchedVersion = 0x0432
const stockOsHash = 'b4bb4cb71066764a4d658c9ee87b54257d672ca74b00653ef01578b88faaafbc'

function findDiskOs(image) {
    if (image.length < 4 * blockSize || image.length % blockSize !== 0) {
        throw new Error('Expected a raw Akai hard disk image with 8 KiB filesystem blocks')
    }
    const partitionBlocks = image.readUInt16LE(0)
    if (partitionBlocks < 4 || partitionBlocks > 0x1e00 || partitionBlocks * blockSize > image.length) {
        throw new Error('Invalid first partition size')
    }
    for (let index = 0; index < 98; index++) {
        if (image.readUInt16LE(2 + 2 * index) !== ((index * 3333) & 0xffff)) {
            throw new Error('Missing Akai hard disk partition signature')
        }
    }

    const directoryBlock = image.readUInt16LE(rootDirectory + 14)
    if (image[rootDirectory + 12] !== 1 || directoryBlock < 3 || directoryBlock >= partitionBlocks) {
        throw new Error('Expected an S1000 volume in the first partition’s first volume slot')
    }
    const entries = []
    for (let index = 0; index < 126; index++) {
        const offset = directoryBlock * blockSize + 24 * index
        if (image[offset + 16] === 0x63) entries.push(offset)
    }
    if (entries.length !== 1) throw new Error('Expected exactly one OS file in the first volume')
    const [entry] = entries
    const size = image.readUIntLE(entry + 17, 3)
    if (image.readUInt16LE(entry + 22) !== stockVersion || size !== 0x18f40) {
        throw new Error('Expected the stock S1000 OS 4.40 disk file')
    }

    let block = image.readUInt16LE(entry + 20)
    const blocks = new Set()
    const firmware = Buffer.alloc(size)
    for (let offset = 0; offset < size; offset += blockSize) {
        if (block < 3 || block >= partitionBlocks || block === directoryBlock || blocks.has(block)) {
            throw new Error('Invalid OS file allocation chain')
        }
        blocks.add(block)
        const source = block * blockSize
        image.copy(firmware, offset, source, source + Math.min(size - offset, blockSize))
        block = image.readUInt16LE(fatOffset + 2 * block)
    }
    if (block !== 0xc000) throw new Error('Missing end marker in the OS file allocation chain')
    const hash = createHash('sha256').update(firmware).digest('hex')
    if (hash !== stockOsHash) throw new Error(`Unsupported S1000 disk OS SHA-256: ${hash}`)
    return { entry, blocks, firmware }
}

function assembleDiskPayload(nasm) {
    const directory = mkdtempSync(join(tmpdir(), 's1000-disk-patch-'))
    const output = join(directory, 'payload.bin')
    try {
        const result = spawnSync(nasm, ['-DDISK_BOOT', '-f', 'bin', join(__dirname, 'v440-midi.asm'), '-o', output], {
            encoding: 'utf8',
        })
        if (result.error) throw result.error
        if (result.status !== 0) throw new Error(`NASM failed: ${result.stderr.trim()}`)
        return readFileSync(output)
    } finally {
        rmSync(output, { force: true })
        rmdirSync(directory)
    }
}

function main([source, destination, nasm = 'nasm', ...extra]) {
    if (!source || !destination || extra.length) {
        throw new Error('Usage: node patch-v450-hds.cjs INPUT.hds OUTPUT.hds [NASM_EXECUTABLE]')
    }
    const image = readFileSync(source)
    const { entry, blocks, firmware } = findDiskOs(image)
    const payload = assembleDiskPayload(nasm)
    // These vacant vectors are part of the disk OS region copied to low RAM.
    const cave = 0x220
    const controllerStorage = 0x3d0
    if (cave + payload.length > controllerStorage || firmware.subarray(cave, 0x3f0).some(Boolean)) {
        throw new Error('Disk OS payload or controller storage overlaps stock data')
    }
    installMidiHooks(firmware, payload, cave >> 4)
    payload.copy(firmware, cave)
    firmware.writeUInt16LE(patchedVersion, 0x1c)
    image.writeUInt16LE(patchedVersion, entry + 22)
    let offset = 0
    for (const block of blocks) {
        firmware.copy(image, block * blockSize, offset, Math.min(offset + blockSize, firmware.length))
        offset += blockSize
    }
    writeFileSync(destination, image, { flag: 'wx' })
    console.log(`Patched S1000 OS 4.50 disk image written to ${destination}`)
}

try {
    main(process.argv.slice(2))
} catch (error) {
    console.error(error.message)
    process.exitCode = 1
}
