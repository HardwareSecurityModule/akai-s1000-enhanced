const assert = require('node:assert/strict')
const { runMidi } = require('./test-s1000-midi.cjs')

const [patched] = process.argv.slice(2)
if (!patched) throw new Error('Usage: node verify-v440-midi.cjs PATCHED_MAME_ROM_DIRECTORY')

function probe(events, romPath) {
    const { stdout } = runMidi(events, romPath)
    assert.doesNotMatch(stdout, /UNEXPECTED MIDI STORAGE ACCESS/)
    const groups = [[]]
    let bytes = 0
    for (const line of stdout.split(/\r?\n/)) {
        if (line.startsWith('MIDI RX') && ++bytes % 3 === 0) groups.push([])
        const write = /^VOICE ([0-9a-f]{4}) ([0-9a-f]{4}) ffff PC=[0-9a-f]{5}$/.exec(line)
        if (write) groups.at(-1).push(write.slice(1).map(value => parseInt(value, 16)))
    }
    return groups
}

function noteStarts(writes) {
    const low = new Map()
    const starts = []
    for (const [port, data] of writes) {
        if ((port & 0xf000) !== 0x4000) continue
        const voice = (port >> 1) & 15
        const register = (port >> 5) & 7
        const value = data | (((port >> 8) & 3) << 16)
        if (register === 0) low.set(voice, value >> 12)
        if (register === 1 && low.has(voice)) {
            starts.push((value << 6) + low.get(voice))
            low.delete(voice)
        }
    }
    return starts
}

function filterWrites(writes, type) {
    return writes.filter(([port]) => (port & 0xffe0) === type).map(([, value]) => value)
}

function initialization(writes) {
    const pitch = writes.findIndex(([port, data]) => (port & 0xf0e0) === 0x4040 && data !== 0)
    assert.ok(pitch >= 0, 'Expected a voice pitch write')
    return writes.slice(0, pitch + 1)
}

const noteOn = [48, 0x90, 60, 100]
const noteOff = [48, 0x80, 60, 0]
const untouched = [[0, 0xb0, 1, 32], noteOn, noteOff]
assert.deepEqual(initialization(probe(untouched, patched)[2]), initialization(probe(untouched)[2]))
console.log('Stock parity with CC1 and no CC74 or CC20')

for (const [cc, frame, coefficient] of [[0, 279, 0x0074], [64, 364, 0x118c], [127, 447, 0x7ffe]]) {
    const result = probe([[0, 0xb0, 74, cc], [48, 0xb0, 20, cc], noteOn, noteOff], patched)
    const attack = result[3]
    assert.deepEqual(noteStarts(attack), [frame])
    assert.deepEqual(filterWrites(initialization(attack), 0x51a0), [coefficient])
    assert.equal(filterWrites(attack, 0x51c0).at(-1), coefficient)
    console.log(`CC ${cc}: sample frame ${frame}, filter coefficient 0x${coefficient.toString(16)}`)
}

const otherChannel = [[0, 0xb1, 74, 0], [48, 0xb1, 20, 127], noteOn, noteOff]
assert.deepEqual(initialization(probe(otherChannel, patched)[3]), initialization(probe(otherChannel)[3]))
console.log('Channel 2 controls leave channel 1 notes on the stock path')

const held = probe([
    [0, 0x90, 60, 100],
    [48, 0xb0, 74, 0],
    [48, 0xb0, 20, 127],
    [48, 0xb0, 74, 127],
    noteOff,
    noteOn,
    noteOff,
], patched)
assert.deepEqual(noteStarts(held[1]), [278])
assert.ok(filterWrites(held[2], 0x51a0).includes(0x0074))
assert.ok(filterWrites(held[2], 0x51c0).includes(0x0074))
assert.ok(filterWrites(held[4], 0x51a0).includes(0x7ffe))
assert.ok(filterWrites(held[4], 0x51c0).includes(0x7ffe))
for (const writes of held.slice(2, 5)) assert.deepEqual(noteStarts(writes), [])
assert.deepEqual(noteStarts(held[6]), [447])
console.log('CC74 changes a held voice. CC20 changes the next trigger without repositioning the held voice.')

const ccBase = 102
function envelopeInputs(events) {
    const { stdout } = runMidi(events, patched)
    assert.doesNotMatch(stdout, /UNEXPECTED MIDI STORAGE ACCESS/)
    return [...stdout.matchAll(/^ENVELOPE (\d+) (\d+)$/gm)].map(match => match.slice(1).map(Number))
}

const baseline = envelopeInputs([noteOn, noteOff])
assert.deepEqual(baseline.map(([parameter]) => parameter), [0, 1, 2, 3])
const envelopeValues = [0, 32, 64, 127]
const envelopeControls = envelopeValues.map((value, index) => [48, 0xb0, ccBase + index, value])
assert.deepEqual(
    envelopeInputs([...envelopeControls, noteOn, noteOff]),
    [[0, 0], [1, 24], [2, 49], [3, 99]],
)
assert.deepEqual(
    envelopeInputs([...envelopeControls.map(([delta, , cc, value]) => [delta, 0xb1, cc, value]), noteOn, noteOff]),
    baseline,
)
const decayOnly = baseline.map(([parameter, value]) => [parameter, parameter === 1 ? 49 : value])
assert.deepEqual(envelopeInputs([noteOn, [48, 0xb0, ccBase + 1, 64], noteOff, noteOn, noteOff]),
    [...baseline, ...decayOnly])
console.log('Four envelope controls have independent values, preserve untouched stages and affect only new notes on their channel.')
