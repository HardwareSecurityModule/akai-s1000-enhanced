const { spawnSync } = require('node:child_process')
const { createHash } = require('node:crypto')
const { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, rmdirSync, writeFileSync } = require('node:fs')
const { tmpdir } = require('node:os')
const { join, resolve } = require('node:path')
const { installMidiHooks } = require('./v440-midi-hooks.cjs')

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
const minorVersion = 60
const osVersion = `${rom.readUInt16LE(minorVersionOffset + 2)}.${minorVersion}`
rom.writeUInt16LE(minorVersion, minorVersionOffset)
if (rom.subarray(0x4a, 0xaa).some(Boolean) || rom.subarray(0x3fc, 0x400).some(Boolean)) {
    throw new Error('Expected vacant MIDI controller storage in the interrupt vector table')
}
const cave = 0xf9000
const base = 0xe0000
const temporary = mkdtempSync(join(tmpdir(), 's1000-build-'))
try {
    const payloadPath = join(temporary, 'payload.bin')
    run(nasm, ['-f', 'bin', join(__dirname, 'v440-midi.asm'), '-o', payloadPath])
    const payload = readFileSync(payloadPath)
    if (cave + payload.length > 0xffff0) throw new Error('Payload exceeds ROM padding')
    const blank = rom.subarray(cave - base, cave - base + payload.length)
    if (blank.some(byte => byte !== 0)) throw new Error('Payload region overlaps the stock firmware')

    installMidiHooks(rom, payload, cave >> 4)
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
