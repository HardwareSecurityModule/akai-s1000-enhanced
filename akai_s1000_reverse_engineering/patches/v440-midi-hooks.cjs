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

const parameterReads = [
    ['262a64', '2a26fc03'], // SUB AH, [attack]
    ['262a44', '2a06fd03'], // SUB AL, [decay]
    ['268a44', '8a06fe03'], // MOV AL, [sustain]
    ['262a4c', '2a0eff03'], // SUB CL, [release]
]

function expectInstruction(firmware, offset, hex) {
    const expected = Buffer.from(hex, 'hex')
    if (!firmware.subarray(offset, offset + expected.length).equals(expected)) {
        throw new Error(`Unexpected stock instruction at offset 0x${offset.toString(16)}`)
    }
    return expected.length
}

function installMidiHooks(firmware, payload, segment) {
    const tableSize = 14
    if (payload.length < tableSize) throw new Error('Payload is missing its entry table')
    for (const [location, hex, entry] of [...hooks, [0x140c6, '268a4410d7', 6]]) {
        const length = expectInstruction(firmware, location, hex)
        const target = payload.readUInt16LE(2 * entry)
        if (target < tableSize || target >= payload.length) throw new Error('Invalid patch entry offset')
        // Replace complete instructions with a far call and pad any excess bytes.
        firmware.fill(0x90, location, location + length)
        firmware[location] = 0x9a
        firmware.writeUInt16LE(target, location + 1)
        firmware.writeUInt16LE(segment, location + 3)
    }
    for (const [index, location] of [0x140e7, 0x1411f, 0x14169, 0x14154].entries()) {
        const [opcode, replacement] = parameterReads[index]
        expectInstruction(firmware, location, opcode + (12 + index).toString(16))
        Buffer.from(replacement, 'hex').copy(firmware, location)
    }
}

module.exports = { installMidiHooks }
