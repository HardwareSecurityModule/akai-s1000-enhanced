const { spawnSync } = require('node:child_process')
const { createHash } = require('node:crypto')
const { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, rmdirSync, writeFileSync } = require('node:fs')
const { tmpdir } = require('node:os')
const { join, resolve } = require('node:path')

const [destination, nasm = 'nasm'] = process.argv.slice(2)
if (!destination) throw new Error('Usage: node build-v440-midi.cjs OUTPUT_DIRECTORY [NASM_EXECUTABLE]')
const output = resolve(destination)
const stockDirectory = resolve(__dirname, '../../mame/roms')
const chipNames = ['s1000 44 lsb.ic9', 's1000 44 msb.ic10']
const soundRoms = ['s1000.ic11', 's1000.ic12']

function run(file, args, options = {}) {
    const result = spawnSync(file, args, options)
    if (result.error) throw result.error
    if (result.status !== 0) throw new Error(`${file} failed: ${result.stderr}`)
    return result.stdout
}

const stockZip = join(stockDirectory, 's1000.zip')
const chips = chipNames.map(name => run('tar.exe', ['-xOf', stockZip, name]))
if (chips.some(chip => chip.length !== 65536)) throw new Error('Expected two 64 KiB EPROMs')
const rom = Buffer.alloc(131072)
for (const [lane, chip] of chips.entries()) {
    for (let index = 0; index < chip.length; index++) rom[2 * index + lane] = chip[index]
}
const hash = createHash('sha256').update(rom).digest('hex')
if (hash !== '40f2f24ffc12a982726540b9df8697f719c20be7ee95943dc297ef4d7a6cef9c') {
    throw new Error(`Unsupported S1000 ROM SHA-256: ${hash}`)
}
// The OS header stores the decimal minor and major versions as little-endian words.
const minorVersionOffset = 0x1c
const minorVersion = 50
const osVersion = `${rom.readUInt16LE(minorVersionOffset + 2)}.${minorVersion}`
rom.writeUInt16LE(minorVersion, minorVersionOffset)
if (rom.subarray(0x3d0, 0x3f0).some(byte => byte !== 0)) {
    throw new Error('Expected vacant MIDI controller storage in the interrupt vector table')
}
const cave = 0xf9000
const base = 0xe0000
const temporary = mkdtempSync(join(tmpdir(), 's1000-build-'))
try {
    const payloadPath = join(temporary, 'payload.bin')
    run(nasm, ['-f', 'bin', join(__dirname, 'v440-midi.asm'), '-o', payloadPath])
    const payload = readFileSync(payloadPath)
    if (payload.length < 12 || cave + payload.length > 0xffff0) throw new Error('Payload exceeds ROM padding')
    const blank = rom.subarray(cave - base, cave - base + payload.length)
    if (blank.some(byte => byte !== 0)) throw new Error('Payload region overlaps the stock firmware')

    // Replace complete instructions. The payload replays displaced stock instructions.
    function hook(address, hex, entry) {
        const expected = Buffer.from(hex, 'hex')
        const index = address - base
        if (!rom.subarray(index, index + expected.length).equals(expected)) {
            throw new Error(`Unexpected stock instruction at ${address.toString(16)}`)
        }
        const target = payload.readUInt16LE(2 * entry)
        if (target < 12 || target >= payload.length) throw new Error('Invalid patch entry offset')
        rom.fill(0x90, index, index + expected.length)
        rom[index] = 0x9a
        rom.writeUInt16LE(target, index + 1)
        rom.writeUInt16LE(cave >> 4, index + 3)
    }
    hook(0xedd86, '80fa7a7215', 0) // CC dispatch
    hook(0xf3d10, '03c183d200', 1) // Sample start before address packing
    hook(0xf437d, 'a11a68efbac051', 2) // Voice's initial filter coefficient
    hook(0xf4389, 'e8930a24fe', 3) // Voice's initial target
    hook(0xf4828, 'e8f405bac051', 4)
    hook(0xf4de0, 'e83c00bac051', 4)
    hook(0xf4f5d, 'e8bffebac051', 4)
    hook(0xf4e15, 'e80700baa051', 5)
    payload.copy(rom, cave - base)

    mkdirSync(output)
    const mameDirectory = join(output, 'mame-roms')
    mkdirSync(mameDirectory)
    for (const [lane, name] of chipNames.entries()) {
        const chip = Buffer.alloc(65536)
        for (let index = 0; index < chip.length; index++) chip[index] = rom[2 * index + lane]
        writeFileSync(join(output, name), chip)
    }
    const soundRoms = ['s1000.ic11', 's1000.ic12']
    for (const name of [...chipNames, ...soundRoms]) {
        const data = chipNames.includes(name)
            ? readFileSync(join(output, name))
            : run('tar.exe', ['-xOf', stockZip, name])
        writeFileSync(join(temporary, name), data)
    }
    run('tar.exe', ['-a', '-cf', join(mameDirectory, 's1000.zip'), ...chipNames, ...soundRoms], { cwd: temporary })
    copyFileSync(join(stockDirectory, 'hd61830.zip'), join(mameDirectory, 'hd61830.zip'))
    console.log(`Experimental ${osVersion} ROM pair written to ${output}`)
    console.log(`Patched MAME ROM directory ${mameDirectory}`)
} finally {
    rmSync(join(temporary, 'payload.bin'), { force: true })
    for (const name of [...chipNames, ...soundRoms]) {
        rmSync(join(temporary, name), { force: true })
    }
    rmdirSync(temporary)
}
