const { spawnSync } = require('node:child_process')
const { mkdtempSync, writeFileSync } = require('node:fs')
const { tmpdir } = require('node:os')
const { join, resolve } = require('node:path')
const { equal } = require('node:assert/strict')

function midiInteger(input, min, max) {
    const value = Number(input)
    if (!/^\d+$/.test(input) || value < min || value > max) {
        throw new Error(`Expected an integer from ${min} to ${max}, got ${input}`)
    }
    return value
}

// Each event has a delta of 0-127 ticks, followed by its complete MIDI message.
function runMidi(events, romPath) {
    const track = Buffer.from([...events.flat(), 0, 0xff, 0x2f, 0])
    // Format 0, one track, 96 ticks per quarter note.
    const header = Buffer.from('4d546864000000060000000100604d54726b00000000', 'hex')
    header.writeUInt32BE(track.length, 18)
    const runDirectory = mkdtempSync(join(tmpdir(), 's1000-midi-'))
    const fixture = join(runDirectory, 'controls.mid')
    writeFileSync(fixture, Buffer.concat([header, track]))

    const workspace = resolve(__dirname, '..', '..')
    const run = spawnSync(join(workspace, 'mame', 'mame.exe'), [
        's1000', '-bios', 'v440', '-rompath', romPath ? resolve(romPath) : join(workspace, 'mame', 'roms'),
        '-noreadconfig', '-video', 'none', '-sound', 'none', '-nothrottle', '-seconds_to_run', '15',
        '-cfg_directory', runDirectory, '-nvram_directory', runDirectory, '-snapshot_directory', runDirectory,
        '-autoboot_delay', '1', '-autoboot_script', join(__dirname, 'mame-midi-probe.lua'),
        '-midiin', fixture,
    ], { encoding: 'utf8' })
    if (run.error) throw run.error
    if (run.status !== 0) throw new Error(`MAME exited with status ${run.status}\n${run.stderr}`)

    const expected = Buffer.from(events.flatMap(event => event.slice(1))).toString('hex')
    const actual = [...run.stdout.matchAll(/^MIDI RX ([0-9a-f]{2}) /gm)].map(match => match[1]).join('')
    equal(actual, expected, `MIDI bytes received (see fixture in ${runDirectory})`)
    return { stdout: run.stdout, stderr: run.stderr, runDirectory }
}

module.exports = { runMidi }

if (require.main === module) {
    const [cutoff = '127', sampleStart = '127', channel = '1', romPath] = process.argv.slice(2)
    const channelIndex = midiInteger(channel, 1, 16) - 1
    const events = [
        [0, 0xb0 + channelIndex, 74, midiInteger(cutoff, 0, 127)],
        [96, 0xb0 + channelIndex, 20, midiInteger(sampleStart, 0, 127)],
        [96, 0x90 + channelIndex, 60, 100],
        [96, 0x80 + channelIndex, 60, 0],
    ]
    const run = runMidi(events, romPath)
    process.stdout.write(run.stdout)
    process.stderr.write(run.stderr)
    console.log('All 12 MIDI bytes reached the emulated S1000 serial input.')
    console.log(`Run directory ${run.runDirectory}`)
}
