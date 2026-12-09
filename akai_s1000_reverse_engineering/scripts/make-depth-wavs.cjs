const { mkdirSync, readFileSync, writeFileSync } = require('node:fs')
const { join } = require('node:path')

function pcmData(wav) {
    if (wav.length < 12 || wav.toString('ascii', 0, 4) !== 'RIFF' || wav.toString('ascii', 8, 12) !== 'WAVE') {
        throw new Error('Expected a RIFF WAVE file')
    }
    const end = 8 + wav.readUInt32LE(4)
    if (end > wav.length || end < 12) throw new Error('Invalid RIFF length')
    let format
    let data
    for (let offset = 12; offset < end;) {
        if (end - offset < 8) throw new Error('Truncated WAV chunk header')
        const tag = wav.toString('ascii', offset, offset + 4)
        const length = wav.readUInt32LE(offset + 4)
        const start = offset + 8
        offset = start + length + (length & 1)
        if (offset > end) throw new Error('Truncated WAV chunk')
        if (tag === 'fmt ') {
            if (format) throw new Error('Duplicate WAV format chunk')
            format = wav.subarray(start, start + length)
        }
        if (tag === 'data') {
            if (data) throw new Error('Multiple WAV audio chunks are unsupported')
            data = { start, length }
        }
    }
    if (!format || format.length < 16 || format.readUInt16LE(0) !== 1
        || format.readUInt16LE(2) !== 1 || format.readUInt16LE(12) !== 2
        || format.readUInt16LE(14) !== 16 || !data || !data.length || data.length % 2 !== 0) {
        throw new Error('Expected a nonempty 16-bit mono PCM WAV')
    }
    return data
}

function main([input, output, stem, ...extra]) {
    if (!input || !output || !stem || extra.length || !/^[A-Z0-9]{1,9}$/.test(stem)) {
        throw new Error('Usage: node make-depth-wavs.cjs INPUT.wav NEW_OUTPUT_DIRECTORY STEM (1–9 letters or digits, uppercase)')
    }
    const original = readFileSync(input)
    const { start, length } = pcmData(original)
    mkdirSync(output)
    for (const bits of [16, 10, 8, 6]) {
        const copy = Buffer.from(original)
        const step = 1 << (16 - bits)
        if (step > 1) {
            for (let offset = start; offset < start + length; offset += 2) {
                const word = copy.readInt16LE(offset)
                const quantized = Math.round(word / step) * step
                copy.writeInt16LE(Math.min(quantized, 32768 - step), offset)
            }
        }
        const name = `${stem}-${bits}.wav`
        writeFileSync(join(output, name), copy, { flag: 'wx' })
        console.log(name)
    }
}

try {
    main(process.argv.slice(2))
} catch (error) {
    console.error(error.message)
    process.exitCode = 1
}
