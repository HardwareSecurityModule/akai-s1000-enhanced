// Offsets in the interleaved ROM and the stock disk OS file.
const hooks = [
    [0xdd86, '80fa7a7215', 0], // CC dispatch
    [0x13d10, '03c183d200', 1], // Sample start before address packing
    [0x1437d, 'a11a68efbac051', 2], // Initial filter coefficient
    [0x14389, 'e8930a24fe', 3], // Initial target
    [0x14828, 'e8f405bac051', 4],
    [0x14de0, 'e83c00bac051', 4],
    [0x14f5d, 'e8bffebac051', 4],
    [0x14e15, 'e80700baa051', 5],
]

function installMidiHooks(firmware, payload, segment) {
    if (payload.length < 12) throw new Error('Payload is missing its entry table')
    for (const [offset, hex, entry] of hooks) {
        const expected = Buffer.from(hex, 'hex')
        if (!firmware.subarray(offset, offset + expected.length).equals(expected)) {
            throw new Error(`Unexpected stock instruction at offset 0x${offset.toString(16)}`)
        }
        const target = payload.readUInt16LE(2 * entry)
        if (target < 12 || target >= payload.length) throw new Error('Invalid patch entry offset')
        // Replace complete instructions with a far call and pad any excess bytes.
        firmware.fill(0x90, offset, offset + expected.length)
        firmware[offset] = 0x9a
        firmware.writeUInt16LE(target, offset + 1)
        firmware.writeUInt16LE(segment, offset + 3)
    }
}

module.exports = { installMidiHooks }
