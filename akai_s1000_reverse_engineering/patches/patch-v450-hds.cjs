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
const patchedVersion = 0x043c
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

function assembleDiskPayload(nasm, source, defines = []) {
    const directory = mkdtempSync(join(tmpdir(), 's1000-disk-patch-'))
    const output = join(directory, 'payload.bin')
    try {
        const result = spawnSync(nasm, ['-DDISK_BOOT', ...defines, '-f', 'bin', join(__dirname, source), '-o', output], {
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

function installCrushHook(firmware, offset, expected, target, segment) {
    const bytes = Buffer.from(expected, 'hex')
    if (!firmware.subarray(offset, offset + bytes.length).equals(bytes)) {
        throw new Error(`Unexpected stock instruction at ${offset.toString(16)}`)
    }
    firmware[offset] = 0x9a
    firmware.writeUInt16LE(target, offset + 1)
    firmware.writeUInt16LE(segment, offset + 3)
    firmware.fill(0x90, offset + 5, offset + bytes.length)
}

function installBitMenu(firmware) {
    const original = Buffer.from('(HOLD only)\x8a\x03\x38SLCT PARA TIME RATE', 'latin1')
    const replacement = Buffer.from('(HOLD)\x8a\x03\x38SLCT PARA TIME RATE BIT ', 'latin1')
    const footer = 0x2eab
    const handler = 0xf9a1
    const action = 0x2eea
    if (original.length !== replacement.length
        || !firmware.subarray(footer, footer + original.length).equals(original)
        || firmware.readUInt16LE(action) !== 0x8dc0
        || firmware.subarray(handler, handler + 15).some(Boolean)) {
        throw new Error('Unexpected ED.2 menu layout')
    }
    replacement.copy(firmware, footer)
    firmware.writeUInt16LE(0x8dc1, action)
    // Return through the stock no-op handler when no sample is loaded.
    // Otherwise flag the batch and jump to the ordinary COPY action.
    Buffer.from('803ef8620074f8c6065c00ffe90000', 'hex').copy(firmware, handler)
    firmware.writeInt16LE(0xa1b0 - (handler + 15), handler + 13)
}

function main([source, destination, ...options]) {
    const mode = options.at(-1)
    const heldCrush = mode === '--crush-prototype'
    const noteCrush = mode === '--crush-note-on'
    const release = mode === '--v61'
    if (heldCrush || noteCrush || release) options.pop()
    const [nasm = 'nasm'] = options
    if (!source || !destination || options.length > 1) {
        throw new Error('Usage: node patch-v450-hds.cjs INPUT.hds OUTPUT.hds [NASM_EXECUTABLE] [--crush-prototype | --crush-note-on | --v61]')
    }
    const image = readFileSync(source)
    const { entry, blocks, firmware } = findDiskOs(image)
    const assembly = heldCrush ? 'crush-prototype.asm' : noteCrush ? 'crush-note-on.asm' : 'v440-midi.asm'
    const payload = assembleDiskPayload(nasm, assembly, release ? ['-DENV2_CC', '-DATTACK_TRACK'] : [])
    // These vacant vectors are part of the disk OS region copied to low RAM.
    const cave = 0x200
    const envelopeScratch = 0x3fc
    const copyTail = 0x60
    const mainBytes = noteCrush ? payload.readUInt16LE(8) : payload.length
    if ((!release && cave + mainBytes > envelopeScratch) || (noteCrush && copyTail + payload.length - mainBytes > 0xaa)
        || firmware.subarray(cave, 0x400).some(Boolean) || firmware.subarray(0x4a, 0xaa).some(Boolean)) {
        throw new Error('Disk OS payload or controller storage overlaps stock data')
    }
    if (release) {
        // Use the diagnostic display scratch area. Keep the MIDI input ring at 0100h free.
        const offset = 0x17180
        const segment = 0x3a64
        const monitor = 0x180ba
        if (offset + payload.length >= monitor - 0x40 || firmware.subarray(offset, offset + payload.length).some(Boolean)
            || !firmware.subarray(monitor, monitor + 11).equals(Buffer.from('f9eb01f8501eb8003a8ed8', 'hex'))) {
            throw new Error('Unexpected diagnostic monitor layout')
        }
        Buffer.from('eb01905589e5816606fffe5dcf', 'hex').copy(firmware, monitor)
        installMidiHooks(firmware, payload, segment)
        installCrushHook(firmware, 0x1419d, '268a440bd7', payload.readUInt16LE(14), segment)
        installCrushHook(firmware, 0x14067, '268a4407d7', payload.readUInt16LE(16), segment)
        installCrushHook(firmware, 0x14070, '268a4408b62b', payload.readUInt16LE(18), segment)
        installCrushHook(firmware, 0x140f8, 'bf30608ac4', payload.readUInt16LE(20), segment)
        payload.copy(firmware, offset)
    } else if (heldCrush || noteCrush) {
        const dispatch = noteCrush ? payload.readUInt16LE(0) : 0
        installCrushHook(firmware, 0xdd86, '80fa7a7215', dispatch, cave >> 4)
        if (noteCrush) {
            installCrushHook(firmware, 0x139bc, 'a3b8688ade', payload.readUInt16LE(2), cave >> 4)
            installCrushHook(firmware, 0xbf40, '813e3c650001', payload.readUInt16LE(4), cave >> 4)
            installCrushHook(firmware, 0xa1b6, '803ef862fa', payload.readUInt16LE(6), cave >> 4)
            installCrushHook(firmware, 0xa224, 'e8e6f9e875d9', 0, copyTail >> 4)
            payload.copy(firmware, copyTail, mainBytes)
            installBitMenu(firmware)
        }
    } else {
        installMidiHooks(firmware, payload, cave >> 4)
    }
    if (!release) payload.copy(firmware, cave, 0, mainBytes)
    const version = release ? 0x060a : heldCrush ? 0x043d : noteCrush ? 0x0441 : patchedVersion
    firmware.writeUInt16LE(version, 0x1c)
    // At boot, 040D copies the major version from 001E to 001D.
    if (release) firmware[0x1e] = version >> 8
    image.writeUInt16LE(version, entry + 22)
    let offset = 0
    for (const block of blocks) {
        firmware.copy(image, block * blockSize, offset, Math.min(offset + blockSize, firmware.length))
        offset += blockSize
    }
    writeFileSync(destination, image, { flag: 'wx' })
    console.log(`Patched S1000 OS ${version >> 8}.${String(version & 0xff).padStart(2, '0')} disk image written to ${destination}`)
}

try {
    main(process.argv.slice(2))
} catch (error) {
    console.error(error.message)
    process.exitCode = 1
}
