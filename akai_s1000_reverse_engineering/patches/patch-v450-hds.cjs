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
        const result = spawnSync(nasm, ['-DDISK_BOOT', ...defines, '-I', join(__dirname, '/'), '-f', 'bin', join(__dirname, source), '-o', output], {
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

function installBitMenu(firmware, menuEntry, menuSegment) {
    const original = Buffer.from('loop tune offset:     cents (HOLD only)\x8a\x03\x38SLCT PARA TIME RATE\x8a\xd8\x38REV', 'latin1')
    const replacement = Buffer.from('loop tune (HOLD):     cts\x8a\x03\x38SLCT PARA TIME RATE BIT  10b  02x\x8a\xd8\x38REV', 'latin1')
    const footer = 0x2e8f
    const trampoline = 0xf9a1
    const keys = 0x2ed9
    const actions = 0x2ee9
    const stockActions = Buffer.from('00c08d00c08d008756', 'hex')
    if (original.length !== replacement.length
        || !firmware.subarray(footer, footer + original.length).equals(original)
        || !firmware.subarray(keys, keys + 3).equals(Buffer.from([0x24, 0xe5, 0xe6]))
        || !firmware.subarray(actions, actions + stockActions.length).equals(stockActions)
        || firmware.subarray(trampoline, trampoline + 15).some(Boolean)) {
        throw new Error('Unexpected ED.2 menu layout')
    }
    replacement.copy(firmware, footer)
    for (let key = 0; key < 3; key++) {
        firmware[keys + key] = 0x24 + key
        firmware[actions + 3 * key] = key
        firmware.writeUInt16LE(0x8dc1, actions + 3 * key + 1)
    }
    // Dispatch BIT, depth select and hold adjust through one trampoline.
    // The far handler returns the next stock near address in AX.
    firmware[trampoline] = 0x9a
    firmware.writeUInt16LE(menuEntry, trampoline + 1)
    firmware.writeUInt16LE(menuSegment, trampoline + 3)
    Buffer.from('ffe0', 'hex').copy(firmware, trampoline + 5)
}

function installPresetBank(firmware, payload, bitChunk, bitControls) {
    const codeOffset = 0x17180
    const diagnosticEntry = 0x180ba
    const segment = 0x3a00
    const page = 0x104
    const trampoline = 0xf9a1
    const text = Buffer.from(
        '\x8a\x00\x00SELECTED 0\x8a\x00\x09'
        + '0 CLEAN     1 BIT      2 COL HOLD\x8a\x00\x12'
        + '3 COL LIN   4 COL BAND 5 BRIGHT\x8a\x00\x1b'
        + '6 PITCH 1.5 7 DIRECT\x8a\x00\x24'
        + '8 CRUNCH10  9 CRUNCH8\x8a\x03\x38'
        + 'PREV NEXT MAKE BITS\x8a\xd8\x38BACK\xff', 'latin1')
    const keys = Buffer.from([0, 0, 0x20, 0x21, 0x22, 0x23, 0xe4, 0xe5, 0xe6, 0x27])
    const actions = Buffer.alloc(24)
    for (let i = 0; i < 8; i++) {
        const arg = [4, 5, 6, 8, null, null, null, 7][i]
        actions[3 * i] = arg ?? 0
        actions.writeUInt16LE(arg === null ? 0x8dc0 : 0x8dc1, 3 * i + 1)
    }
    const pointers = Buffer.alloc(8)
    const textStart = page + pointers.length
    const keyStart = textStart + text.length
    const actionStart = keyStart + keys.length
    const fieldStart = actionStart + actions.length
    for (const [i, address] of [textStart, actionStart, fieldStart, keyStart].entries()) {
        pointers.writeUInt16LE(address, i * 2)
    }
    const descriptor = Buffer.concat([pointers, text, keys, actions, Buffer.from([0])])
    const body = Buffer.concat([payload, bitControls])
    const fallback = body.readUInt16LE(8)
    const adjust = body.readUInt16LE(10)
    const diagnosticStart = Buffer.from('f9eb01f8501eb8003a8ed8', 'hex')
    if (page + descriptor.length > 0x200
        || codeOffset + body.length > diagnosticEntry - 0x40
        || firmware.subarray(codeOffset, codeOffset + body.length).some(Boolean)
        || !firmware.subarray(diagnosticEntry, diagnosticEntry + diagnosticStart.length).equals(diagnosticStart)) {
        throw new Error('Sample presets overlap stock data or the BIT patch')
    }
    descriptor.copy(firmware, page)
    body.writeUInt16LE(bitChunk, fallback)
    body.writeInt16LE(payload.length - (adjust + 2), adjust)
    body.copy(firmware, codeOffset)
    // Both debugger vectors enter here, at offsets 0 and 3. Return without
    // drawing the monitor or saving video RAM over the new extension.
    // Clear the trap flag in the interrupt frame before resuming.
    Buffer.from('eb01905589e5816606fffe5dcf', 'hex').copy(firmware, diagnosticEntry)
    installCrushHook(firmware, 0x7a42, '8a1e5c642aff', payload.readUInt16LE(0), segment)
    firmware[0x7a47] = 0xc3
    // Retarget the PCM writer hook already installed by the BIT patch.
    firmware.writeUInt16LE(payload.readUInt16LE(4), 0xbf41)
    firmware.writeUInt16LE(segment, 0xbf43)
    firmware[0x2ee9] = 3
    Buffer.from('PRST').copy(firmware, 0x2ebf)
    firmware.writeUInt16LE(payload.readUInt16LE(2), trampoline + 1)
    firmware.writeUInt16LE(segment, trampoline + 3)
    // This near wrapper clears the render request even if COPY exits early.
    firmware[trampoline + 7] = 0xe8
    firmware.writeInt16LE(0x35d0 - (trampoline - 0x6be0 + 10), trampoline + 8)
    firmware[trampoline + 10] = 0xea
    firmware.writeUInt16LE(payload.readUInt16LE(6), trampoline + 11)
    firmware.writeUInt16LE(segment, trampoline + 13)
}

function installV451Features(firmware, payload, midiPayload) {
    const extension = 0x17180
    const segment = 0x3a00
    const monitor = 0x180ba
    const bridge = 0xf9a1
    if (extension + payload.length >= monitor - 0x40
        || firmware.subarray(extension, extension + payload.length).some(Boolean)
        || firmware.subarray(bridge, bridge + 15).some(Boolean)
        || !firmware.subarray(monitor, monitor + 11).equals(Buffer.from('f9eb01f8501eb8003a8ed8', 'hex'))
        || midiPayload.readUInt16LE(0) !== 0xe) {
        throw new Error('OS 4.51 features overlap stock data or the MIDI patch')
    }
    payload.copy(firmware, extension)
    Buffer.from('eb01905589e5816606fffe5dcf', 'hex').copy(firmware, monitor)
    firmware.writeUInt16LE(payload.readUInt16LE(0), 0xdd87)
    firmware.writeUInt16LE(segment, 0xdd89)
    installCrushHook(firmware, 0x13836, 'c606086800', payload.readUInt16LE(2), segment)
    installCrushHook(firmware, 0x142d5, 'ff0686692bc0', payload.readUInt16LE(4), segment)
    installCrushHook(firmware, 0x14bd0, 'e862ff0384a000', payload.readUInt16LE(6), segment)
    installCrushHook(firmware, 0xdcce, '3cf872187501', payload.readUInt16LE(10), segment)
    installCrushHook(firmware, 0x14948, 'a093698ac8f6a48700', payload.readUInt16LE(12), segment)
    installCrushHook(firmware, 0x9852, 'bff6a8be0000', payload.readUInt16LE(18), segment)
    installGlideBridge(firmware, bridge, payload.readUInt16LE(8), segment)
    installSampleTools(firmware, payload, segment)
}

function installGlideBridge(firmware, bridge, advance, segment) {
    // Replay both stock periodic updates after stepping the glide.
    if (!firmware.subarray(0x146a4, 0x146aa).equals(Buffer.from('e85401e83502', 'hex'))) {
        throw new Error('Unexpected voice update instructions')
    }
    firmware[0x146a4] = 0xe8
    firmware.writeInt16LE(0x8dc1 - 0xdac7, 0x146a5)
    firmware.fill(0x90, 0x146a7, 0x146aa)
    firmware[bridge] = 0x9a
    firmware.writeUInt16LE(advance, bridge + 1)
    firmware.writeUInt16LE(segment, bridge + 3)
    firmware[bridge + 5] = 0xe8
    firmware.writeInt16LE(0xdc1b - 0x8dc9, bridge + 6)
    firmware[bridge + 8] = 0xe9
    firmware.writeInt16LE(0xdcff - 0x8dcc, bridge + 9)
    firmware[bridge + 11] = 0xe8
    firmware.writeInt16LE(0xdf55 - 0x8dcf, bridge + 12)
    firmware[bridge + 14] = 0xcb
}

function installSampleTools(firmware, payload, segment) {
    const descriptors = 0x100
    const actionBridge = 0x81b8
    const footer = 0x2eab
    const oldFooter = Buffer.from('(HOLD only)\x8a\x03\x38SLCT PARA TIME RATE', 'latin1')
    const newFooter = Buffer.from('(HOLD)\x8a\x03\x38SLCT PARA TIME RATE TOOL', 'latin1')
    const pitchFooter = 0x378c
    const pitchTitle = 0x36e9
    const oldPitchTitle = Buffer.from('PITCH & MOD (COMMON)', 'ascii')
    const newPitchTitle = Buffer.from('PITCH & MOD', 'ascii')
    const oldPitchFooter = Buffer.from('LFO desync:\x8a\x03\x38SLCT KGRP MIDI \x00OUT\x00 PTCH', 'latin1')
    const newPitchFooter = Buffer.from('dsync:\x8a\x03\x38SLCT KGRP MIDI \x00OUT\x00 PTCH LOFF GLID\xff', 'latin1')
    const screen = Buffer.from('\x8a\x00\x00SAMPLE TOOLS   \x8a\x00\x12Snap trim start, end or loop start'
        + '\x8a\x00\x1bPING copies the selected loop\x8a\x03\x38STRT END  LOOP PING\x8a\xd8\x38BACK\xff', 'latin1')
    const glideText = 0x1a0
    const glideScreen = Buffer.from('\x8a\x00\x00PORTAMENTO OFF 016\x8a\x03\x38-1   +1   +10  ON/OFF\x8a\xd8\x38BACK\xff', 'latin1')
    const keys = Buffer.from([0, 0, 0x20, 0x21, 0x22, 0x23, 0xe4, 0xe5, 0xe6, 0x27])
    const actions = Buffer.alloc(24)
    const nearAction = actionBridge - 0x6be0
    for (const [i, command] of [1, 2, 3, 4, 0, 0, 0, 6].entries()) {
        actions[i * 3] = command
        actions.writeUInt16LE(command ? nearAction : 0x8dc0, i * 3 + 1)
    }
    const pointers = Buffer.alloc(8)
    const text = descriptors + pointers.length
    const key = text + screen.length
    const action = key + keys.length
    const fields = action + actions.length
    for (const [i, address] of [text, action, fields, key].entries()) pointers.writeUInt16LE(address, i * 2)
    if (fields >= glideText || glideText + glideScreen.length > 0x1f0
        || firmware.subarray(descriptors, 0x200).some(Boolean)
        || firmware.subarray(actionBridge, actionBridge + 8).some(Boolean)
        || !firmware.subarray(footer, footer + oldFooter.length).equals(oldFooter)
        || firmware.readUInt16LE(0x2eea) !== 0x8dc0
        || !firmware.subarray(pitchTitle, pitchTitle + oldPitchTitle.length).equals(oldPitchTitle)
        || !firmware.subarray(pitchFooter, pitchFooter + oldPitchFooter.length).equals(oldPitchFooter)
        || firmware.readUInt16LE(0x37ce) !== 0x8dc0 || firmware.readUInt16LE(0x37d1) !== 0x8dc0) {
        throw new Error('Unexpected Sample Tools page layout')
    }
    Buffer.concat([pointers, screen, keys, actions, Buffer.from([0])]).copy(firmware, descriptors)
    glideScreen.copy(firmware, glideText)
    newFooter.copy(firmware, footer)
    firmware[0x2ee9] = 5
    firmware.writeUInt16LE(nearAction, 0x2eea)
    Buffer.concat([newPitchTitle, firmware.subarray(pitchTitle + oldPitchTitle.length, pitchFooter), newPitchFooter])
        .copy(firmware, pitchTitle)
    firmware[0x37bb] = 0x25
    firmware[0x37cd] = 7
    firmware.writeUInt16LE(nearAction, 0x37ce)
    firmware[0x37bc] = 0x26
    firmware[0x37d0] = 8
    firmware.writeUInt16LE(nearAction, 0x37d1)
    firmware[actionBridge] = 0x9a
    firmware.writeUInt16LE(payload.readUInt16LE(16), actionBridge + 1)
    firmware.writeUInt16LE(segment, actionBridge + 3)
    Buffer.from('ffe0', 'hex').copy(firmware, actionBridge + 5)
    installCrushHook(firmware, 0x7a42, '8a1e5c642aff', payload.readUInt16LE(14), segment)
    firmware[0x7a47] = 0xc3
}

function installPing(firmware, code, slices = false) {
    // Both stock monitor vectors already return through the disabled
    // entry at 180BA. Reuse its unreachable body, not the MIDI ring.
    const start = 0x18100
    const footer = Buffer.from('(HOLD only)\x8a\x03\x38SLCT PARA TIME RATE', 'latin1')
    if (start + code.length > (slices ? 0x18e20 : 0x185ba) || firmware[0x180c6] !== 0xcf
        || firmware.toString('ascii', 0x2e2e, 0x2e43) !== 'PARAMETERS of sample:'
        || !firmware.subarray(0x2eab, 0x2eab + footer.length).equals(footer)
        || firmware.readUInt16LE(0x2eea) !== 0x8dc0)
        throw new Error('Unexpected ping-pong layout, bytes ' + code.length)
    code.copy(firmware, start)
    firmware.write('PING: --      sample:', 0x2e2e, 'ascii')
    firmware.write('(HOLD)\x8a\x03\x38SLCT PARA TIME RATE PING', 0x2eab, 'latin1')
    firmware[0x2ee9] = 5
    firmware.writeUInt16LE(0x81b8 - 0x6be0, 0x2eea)
}

function installSlices(fw, trace, phrases) {
    // Extend the disabled diagnostic monitor through 18F2F. Its last
    // 272 bytes now hold the glide key lists formerly at DS:02E0.
    fw.fill(0,0x18e20,0x18f30)
    const base = 0x2e0
    const rows = [
        'SLICE   00/00    NOTE 00       ----',
        'Frame 00000000    Data step 0000',
        'Start 00000000     End 00000000',
        'CURSOR selects    DATA moves cut',
        phrases ? 'Mode CUT   ZSTA/ZEND trim ' : trace ? 'C-- N--- ---- ------------' : 'ZSTA/ZEND edit sample trim',
        phrases ? 'AUTO MRGE THRU STEP ZERO ZSTA ZEND BACK' : 'AUTO PREV NEXT STEP ZERO ZSTA ZEND BACK'
    ]
    const text = Buffer.concat([...rows.flatMap((s,i) => [
        Buffer.from([0x8a,i===5?3:0,[0,11,21,32,42,56][i]]),Buffer.from(s)]),
        Buffer.from([255])])
    const keys = Buffer.from([0,0,32,33,34,35,36,37,38,39])
    const actions = Buffer.alloc(24)
    for (let i=0;i<8;i++) {
        actions[i*3]=i+1
        actions.writeUInt16LE(0x81b8-0x6be0,i*3+1)
    }
    const key=base+8+text.length
    const table=key+10
    const fields=table+24
    if (fields>=0x3f0 || fw.subarray(base,fields+1).some(Boolean)) throw Error('Slice page overflow')
    for (const [i,p] of [base+8,table,fields,key].entries()) fw.writeUInt16LE(p,base+i*2)
    Buffer.concat([text,keys,actions,Buffer.from([0])]).copy(fw,base+8)
    const footer=Buffer.from('\x8a\x03\x38SLCT PARA TIME RATE CHOP SLCE','latin1')
    footer.copy(fw,0x2ecc-footer.length)
    fw[0x2eda]=0x25
    fw[0x2eec]=6
    fw.writeUInt16LE(0x81b8-0x6be0,0x2eed)
}

function installPortamento(firmware, payload, segment, auto, wheels, mono, sh101) {
    const bridge = 0xf9a1
    const action = 0x81b8
    const title = 0x36e9
    const footerEnd = 0x37b3
    const oldTitle = Buffer.from('PITCH & MOD (COMMON)')
    if (firmware.subarray(bridge, bridge + 15).some(Boolean)
        || firmware.subarray(action, action + 7).some(Boolean)
        || !firmware.subarray(title, title + oldTitle.length).equals(oldTitle)
        || firmware[footerEnd] !== 0xff || firmware.readUInt16LE(0x37d1) !== 0x8dc0) {
        throw new Error('Unexpected portamento bridge or pitch page layout')
    }
    const entry = n => payload.readUInt16LE(22 + 2 * n)
    firmware.writeUInt16LE(entry(0), 0xdd87)
    installCrushHook(firmware, 0x13836, 'c606086800', entry(1), segment)
    installCrushHook(firmware, 0x142d5, 'ff0686692bc0', entry(2), segment)
    installCrushHook(firmware, 0x14bd0, 'e862ff0384a000', entry(3), segment)
    installGlideBridge(firmware, bridge, entry(4), segment)
    installCrushHook(firmware, 0x7a42, '8a1e5c642aff', entry(5), segment)
    firmware[0x7a47] = 0xc3
    installCrushHook(firmware, 0x9852, 'bff6a8be0000', entry(7), segment)
    if (auto) installCrushHook(firmware, 0x14e38, '8ae28be88afe', entry(8), segment)
    if (wheels) installCrushHook(firmware, 0x7927, '8a16c4620ad2', entry(9), segment)
    if (mono) installCrushHook(firmware, 0x138d0, '268a4411a2fe67', entry(10), segment)
    // Use ten title bytes for the F7 legend without moving the key table.
    firmware.copyWithin(title + 10, title + oldTitle.length, footerEnd)
    firmware.write('PITCH/MOD ', title, 'ascii')
    firmware.write('      GLID', footerEnd - 10, 'ascii')
    firmware[0x37bc] = 0x26
    firmware[0x37d0] = 8
    firmware.writeUInt16LE(action - 0x6be0, 0x37d1)
    firmware[action] = 0x9a
    firmware.writeUInt16LE(entry(6), action + 1)
    firmware.writeUInt16LE(segment, action + 3)
    firmware.writeUInt16LE(0xe0ff, action + 5)

    const screen = Buffer.from(wheels
        ? '\x8a\x00\x00PORTAMENTO        \x8a\x00\x0e  Mode   [OFF ]\x8a\x00\x1a  Time   [016 ]'
          + '\x8a\x6c\x0e                \x8a\x6c\x1a[----------------]'
          + '\x8a\x00\x29  CURSOR selects    DATA changes\x8a\x03\x38-10  -1   +1   +10  MODE\x8a\xd8\x38BACK\xff'
        : auto
        ? '\x8a\x00\x00PORTAMENTO OFF  016\x8a\x03\x38-1   +1   +10  MODE\x8a\xd8\x38BACK\xff'
        : '\x8a\x00\x00PORTAMENTO OFF 016\x8a\x03\x38-1   +1   +10  ON/OFF\x8a\xd8\x38BACK\xff', 'latin1')
    const keys = Buffer.from([0, 0, 0x20, 0x21, 0x22, 0x23, 0xe4, 0xe5, 0xe6, 0x27])
    const actions = Buffer.alloc(24)
    if (wheels) keys[6] = 0x24
    const commands = wheels ? [5, 1, 2, 3, 4, 0, 0, 6] : [1, 2, 3, 4, 0, 0, 0, 6]
    for (const [i, cmd] of commands.entries()) {
        actions[3*i] = cmd
        actions.writeUInt16LE(cmd ? action - 0x6be0 : 0x8dc0, 3*i+1)
    }
    if (sh101) {
        // Borrow one space from each label, keeping the help and bar in place.
        screen.write('[OFF  ]', 32, 'ascii')
        screen.write('[010  ]', 50, 'ascii')
    } else if (mono) screen.write('010', 52, 'ascii')
    const key = 0x208 + screen.length
    const table = key + keys.length
    const fields = table + actions.length
    if (fields >= (mono ? 0x2e0 : 0x3fc)) throw new Error('Glide page overlaps scratch')
    for (const [i, ptr] of [0x208, table, fields, key].entries()) firmware.writeUInt16LE(ptr, 0x200 + 2*i)
    Buffer.concat([screen, keys, actions, Buffer.from([0])]).copy(firmware, 0x208)
}

function main([source, destination, ...options]) {
    const mode = options.at(-1)
    const heldCrush = mode === '--crush-prototype'
    const presetBank = mode === '--preset-bank'
    const v451 = mode === '--v451'
    const noteCrush = mode === '--crush-note-on' || presetBank
    const os62 = mode === '--v62'
    const trace = mode === '--v643'
    const sendTrace = mode === '--v654'
    const switch8 = mode === '--v667'
    const trimStart = mode === '--v670'
    const env2Adsr = trimStart || mode === '--v669'
    const variable8 = env2Adsr || mode === '--v668'
    const saveGlide = variable8 || switch8 || mode === '--v666'
    const jungleEnd = saveGlide || mode === '--v665'
    const jungle = jungleEnd || mode === '--v664'
    const programOne = jungle || mode === '--v663'
    const repeatRender = programOne || mode === '--v662'
    const audition = repeatRender || mode === '--v661'
    const renderChops = audition || mode === '--v660'
    const paired = renderChops || mode === '--v656'
    const persist = paired || mode === '--v655' || sendTrace || mode === '--v653'
    const working = persist || mode === '--v652'
    const goConfirm = working || mode === '--v651'
    const gain = goConfirm || mode === '--v650'
    const phrases = gain || mode === '--v64' || mode === '--v644'
    const slices = phrases || trace || mode === '--v642'
    const out8 = slices || mode === '--v641'
    const chop = out8 || mode === '--v640'
    const slots = mode === '--v636'
    const readITP = slots || mode === '--v635'
    const direction = readITP || mode === '--v634'
    const diagPing = mode === '--v633'
    const nativePing = diagPing || mode === '--v632'
    const ping = chop || direction || nativePing || mode === '--v631'
    const os63 = mode === '--v63'
    const fx = ping || os63 || mode === '--v629'
    const squareCh2 = fx || mode === '--v628'
    const squareSustain = squareCh2 || os62 || mode === '--v627'
    const squareLegato = squareSustain || mode === '--v626'
    const sh101 = squareLegato || mode === '--v625'
    const square = sh101 || mode === '--v624'
    const mono = square || mode === '--v623'
    const wheels = mono || mode === '--v622'
    const auto = wheels || mode === '--v621'
    const glide = auto || mode === '--v620-prototype'
    const release = glide || mode === '--v61'
    const tracking = release || mode === '--attack-track'
    const env2 = mode === '--env2-cc' || tracking
    if (heldCrush || noteCrush || v451 || env2) options.pop()
    const [nasm = 'nasm'] = options
    if (!source || !destination || options.length > 1) {
        throw new Error('Usage: node patch-v450-hds.cjs INPUT.hds OUTPUT.hds [NASM_EXECUTABLE] [--crush-prototype | --crush-note-on | --preset-bank | --v451 | --env2-cc | --attack-track | --v61 | --v62 | --v620-prototype | --v621 | --v622 | --v623 | --v624 | --v625 | --v626 | --v627 | --v628 | --v629 | --v63 | --v631 | --v632 | --v633 | --v634 | --v635 | --v636 | --v640 | --v641 | --v642 | --v643 | --v64 | --v644 | --v650 | --v651 | --v652 | --v653 | --v654 | --v655 | --v656 | --v660 | --v661 | --v662 | --v663 | --v664 | --v665 | --v666 | --v667 | --v668 | --v669 | --v670]')
    }
    const image = readFileSync(source)
    const { entry, blocks, firmware } = findDiskOs(image)
    const assembly = heldCrush ? 'crush-prototype.asm' : noteCrush ? 'crush-note-on.asm' : 'v440-midi.asm'
    const defines = env2 ? ['-DENV2_CC'] : []
    if (tracking) defines.push('-DATTACK_TRACK')
    if (glide) defines.push('-DPORTAMENTO')
    if (auto) defines.push('-DAUTO_GLIDE')
    if (wheels) defines.push('-DGLIDE_WHEELS')
    if (ping) defines.push('-DPING_ACTION')
    if (fx) defines.push('-DFX_SEND')
    if (out8) defines.push('-DOUT8')
    if (paired) defines.push('-DPAIRED')
    if (renderChops) defines.push('-DRENDER_CHOPS')
    if (slices) defines.push('-DSLICE_EDIT')
    if (gain) defines.push('-DGAIN')
    if (squareCh2) defines.push('-DSQUARE_CH2')
    if (squareSustain) defines.push('-DSQUARE_SUSTAIN')
    if (squareLegato) defines.push('-DSQUARE_LEGATO')
    if (sh101) defines.push('-DSH101_LABEL')
    if (switch8) defines.push('-DSWITCH8')
    if (variable8) defines.push('-DVARIABLE8')
    if (env2Adsr) defines.push('-DENV2_ADSR')
    if (trimStart) defines.push('-DTRIM_START')
    if (saveGlide) defines.push('-DSAVE_GLIDE')
    if (square) defines.push('-DSQUARE_TEST')
    if (mono) defines.push('-DMONO_101')
    const payload = assembleDiskPayload(nasm, assembly, defines)
    // These vacant vectors are part of the disk OS region copied to low RAM.
    const cave = 0x200
    const envelopeScratch = 0x3fc
    const copyTail = 0x60
    const menuCave = 0x100
    const mainBytes = noteCrush ? payload.readUInt16LE(8) : payload.length
    const menuOffset = noteCrush ? payload.readUInt16LE(10) : payload.length
    if ((!env2 && cave + mainBytes > envelopeScratch) || copyTail + menuOffset - mainBytes > 0xaa
        || (noteCrush && (menuCave + payload.length - menuOffset > cave
            || firmware.subarray(menuCave, cave).some(Boolean)))
        || firmware.subarray(cave, 0x400).some(Boolean) || firmware.subarray(0x4a, 0xaa).some(Boolean)) {
        throw new Error('Disk OS payload or controller storage overlaps stock data')
    }
    if (env2) {
        // Same display scratch area as 4.51. Keep the MIDI input ring at 0100h free.
        const offset = 0x17180
        const segment = 0x3a64
        const monitor = 0x180ba
        if (offset + payload.length >= monitor - 0x40 || firmware.subarray(offset, offset + payload.length).some(Boolean)
            || !firmware.subarray(monitor, monitor + 11).equals(Buffer.from('f9eb01f8501eb8003a8ed8', 'hex'))) {
            throw new Error('Unexpected diagnostic monitor layout, payload bytes ' + payload.length)
        }
        Buffer.from('eb01905589e5816606fffe5dcf', 'hex').copy(firmware, monitor)
        installMidiHooks(firmware, payload, segment)
        if (env2Adsr) {
            installCrushHook(firmware, 0x1417c, '268a441cd7', payload.readUInt16LE(56), segment)
            for (const [pos, old, replacement] of [
                [0x141c8, '262a6414', '2a26fc03'],
                [0x14205, '262a4415', '2a06fd03'],
                [0x1424f, '268a4416', '8a06fe03'],
                [0x1423a, '262a4c17', '2a0eff03'],
            ]) {
                if (firmware.subarray(pos,pos+4).toString('hex') !== old) throw Error('Unexpected ENV2 read')
                Buffer.from(replacement,'hex').copy(firmware,pos)
            }
        }
        installCrushHook(firmware, 0x1419d, '268a440bd7', payload.readUInt16LE(14), segment)
        installCrushHook(firmware, 0x14067, '268a4407d7', payload.readUInt16LE(16), segment)
        installCrushHook(firmware, 0x14070, '268a4408b62b', payload.readUInt16LE(18), segment)
        if (tracking) installCrushHook(firmware, 0x140f8, 'bf30608ac4', payload.readUInt16LE(20), segment)
        if (glide) installPortamento(firmware, payload, segment, auto, wheels, mono, sh101)
        if (square && !saveGlide) installCrushHook(firmware, 0xa408, 'e820fee9e9f7', payload.readUInt16LE(44), segment)
        if (fx) {
            // EFCT OUT uses the three-digit editor with a private 0..100 limit.
            if (firmware.subarray(0x1cb2,0x1cbc).toString('hex') !== '01013800d710dc10e010')
                throw new Error('Unexpected effect field')
            if (!switch8) firmware[0x1cb2] = 7
            if (!switch8) Buffer.from('0300ff016400','hex').copy(firmware,0x1cb6)
            installCrushHook(firmware, 0x13d47, '26f6443801740380cce0', payload.readUInt16LE(46), segment)
            if (!switch8) {
            // Numeric limit retries branch to 8F28 with AL already clamped.
            // Replace only the preceding three-byte load with a near call.
            if (firmware.subarray(0x8f25,0x8f2c).toString('hex') !== '268a04f6470302')
                throw new Error('Unexpected numeric edit loop')
            installCrushHook(firmware, 0x7799, '000000000000', payload.readUInt16LE(48), segment)
            firmware[0x779e] = 0xc3
            firmware[0x8f25] = 0xe8
            firmware.writeInt16LE(0x7799 - 0x8f28, 0x8f26)
            installCrushHook(firmware, 0x8fa8, '268804b80000', payload.readUInt16LE(50), segment)
            }
        }
        if (chop) {
            let code = assembleDiskPayload(nasm, 'virtual-chop.asm', [...(audition ? ['-DAUDITION'] : []), '-DCC_START=' + payload.readUInt16LE(2), ...(paired ? ['-DPAIRED'] : []), ...(sendTrace ? ['-DSEND_TRACE'] : []), ...(persist ? ['-DPERSIST'] : []), ...(phrases ? ['-DPHRASES'] : []), ...(trace ? ['-DSLICE_TRACE'] : []), ...(slices ? ['-DSLICE_EDIT'] : []),
                ...(variable8 ? ['-DVARIABLE8'] : []), ...(switch8 ? ['-DSWITCH8'] : []), ...(out8 ? ['-DOUT8','-DLEVELS=' + payload.readUInt16LE(52), '-DGAINS=' + payload.readUInt16LE(54)] : [])])
            if (out8) {
                if (firmware.toString('ascii',0x35b9,0x35c1) !== 'efct out') throw new Error('Unexpected OUT page')
                firmware.write('out8 snd',0x35b9,'ascii')
            }
            if (audition) {
                code.copy(firmware,0x180c7,0,0x39)
                code = code.subarray(0x39)
            }
            installPing(firmware, code, slices)
            if (paired) {
                installCrushHook(firmware,0x13a13,'e85401e8320a',0x2254,0x3a00)
                installCrushHook(firmware,0x13ddc,'268a4417d7',0x22cc,0x3a00)
            }
            firmware.write(persist ? 'CHOP -- -- -- sample:' : 'CHOP 08 36-43 sample:', 0x2e2e, 'ascii')
            firmware.write('CHOP', 0x2eab + 29, 'ascii')
            if (slices) installSlices(firmware, trace, phrases)
            installCrushHook(firmware, 0x13c3e, '268b4422268b5424', audition ? 0x1587 : code.readUInt16LE(2), 0x3a00)
            if (firmware[0x13d10] !== 0x9a || firmware.readUInt16LE(0x13d11) !== payload.readUInt16LE(2)
                || firmware.readUInt16LE(0x13d13) !== segment) throw new Error('Missing start CC hook')
            firmware.writeUInt16LE(code.readUInt16LE(4), 0x13d11)
            firmware.writeUInt16LE(0x3a00, 0x13d13)
            installCrushHook(firmware, 0x1404e, '2ac003065a69', code.readUInt16LE(6), 0x3a00)
            installCrushHook(firmware, 0x1435b, 'ba60510ad3', code.readUInt16LE(8), 0x3a00)
        } else if (slots) {
            installPing(firmware, assembleDiskPayload(nasm, 'itp-slots.asm'))
            firmware.write('ITP SLOT - PRESS F5  ', 0x2e2e, 'ascii')
            firmware.write('SLOT', 0x2eab + 29, 'ascii')
        } else if (readITP) {
            installPing(firmware, assembleDiskPayload(nasm, 'itp-read.asm'))
            firmware.write('ITP READ - PRESS F5  ', 0x2e2e, 'ascii')
            firmware.write('READ', 0x2eab + 29, 'ascii')
        } else if (direction) {
            installPing(firmware, assembleDiskPayload(nasm, 'itp-direction.asm'))
            firmware.write('DIR TEST - PRESS F5  ', 0x2e2e, 'ascii')
            firmware.write('DIR?', 0x2eab + 29, 'ascii')
        } else if (nativePing) {
            const code = assembleDiskPayload(nasm, 'native-ping.asm', diagPing ? ['-DPING_DIAG'] : [])
            installPing(firmware, code)
            installCrushHook(firmware, 0x13c56, '268a4411a27f69', code.readUInt16LE(6), 0x3a00)
            installCrushHook(firmware, 0x1435b, 'ba60510ad3', code.readUInt16LE(2), 0x3a00)
            installCrushHook(firmware, 0x14690, 'e8ea3b8af8', code.readUInt16LE(4), 0x3a00)
        } else if (ping) installPing(firmware, assembleDiskPayload(nasm, 'ping-action.asm'))
        payload.copy(firmware, offset)
    } else if (heldCrush || noteCrush) {
        const dispatch = noteCrush ? payload.readUInt16LE(0) : 0
        installCrushHook(firmware, 0xdd86, '80fa7a7215', dispatch, cave >> 4)
        if (noteCrush) {
            installCrushHook(firmware, 0x139bc, 'a3b8688ade', payload.readUInt16LE(2), cave >> 4)
            installCrushHook(firmware, 0xbf40, '813e3c650001', payload.readUInt16LE(4), cave >> 4)
            installCrushHook(firmware, 0xa1b6, '803ef862fa', payload.readUInt16LE(6), cave >> 4)
            installCrushHook(firmware, 0xa224, 'e8e6f9e875d9', 0, copyTail >> 4)
            payload.copy(firmware, copyTail, mainBytes, menuOffset)
            payload.copy(firmware, menuCave, menuOffset)
            installBitMenu(firmware, payload.readUInt16LE(12) - menuOffset, menuCave >> 4)
            if (presetBank) {
                installPresetBank(firmware, assembleDiskPayload(nasm, 'sample-presets.asm'),
                    payload.readUInt16LE(4), payload.subarray(payload.readUInt16LE(12)))
            }
        }
    } else {
        installMidiHooks(firmware, payload, cave >> 4)
        if (v451) installV451Features(firmware, assembleDiskPayload(nasm, 'v451-features.asm'), payload)
    }
    if (!env2) payload.copy(firmware, cave, 0, mainBytes)
    const version = trimStart ? 0x0646 : env2Adsr ? 0x0645 : variable8 ? 0x0644 : switch8 ? 0x0643 : saveGlide ? 0x0642 : jungleEnd ? 0x0641 : jungle ? 0x0640 : programOne ? 0x063f : repeatRender ? 0x063e : audition ? 0x063d : renderChops ? 0x063c : paired ? 0x0638 : mode === '--v655' ? 0x0637 : sendTrace ? 0x0636 : persist ? 0x0635 : working ? 0x0634 : goConfirm ? 0x0633 : gain ? 0x0632 : phrases ? 0x062c : trace ? 0x062b : slices ? 0x062a : out8 ? 0x0629 : chop ? 0x0628 : slots ? 0x0624 : readITP ? 0x0623 : direction ? 0x0622 : diagPing ? 0x0621 : nativePing ? 0x0620 : ping ? 0x061f : os63 ? 0x061e : fx ? 0x061d : squareCh2 ? 0x061c : os62 ? 0x0614 : squareSustain ? 0x061b : squareLegato ? 0x061a : sh101 ? 0x0619 : square ? 0x0618 : mono ? 0x0617 : wheels ? 0x0616 : auto ? 0x0615 : glide ? 0x0614 : release ? 0x060a : tracking ? 0x0445 : env2 ? 0x0444 : v451 ? 0x0433 : presetBank ? 0x0443 : heldCrush ? 0x043d : noteCrush ? 0x0442 : patchedVersion
    let diskOs = firmware
    if (gain) {
        const extra = assembleDiskPayload(nasm, 'sample-gain.asm', working ? ['-DGO_CONFIRM','-DGAIN_WORKING', ...(jungle ? ['-DJUNGLE'] : []), ...(repeatRender ? ['-DREPEAT_RENDER'] : []), ...(renderChops ? ['-DRENDER_CHOPS'] : []), ...(paired ? ['-DPAIRED'] : []), ...(persist ? ['-DPERSIST'] : [])] : goConfirm ? ['-DGO_CONFIRM'] : [])
        if (extra.length !== 0xa00 || firmware.readUInt16LE(0x492) !== 0x16b4 ||
            firmware.subarray(0x469,0x46f).toString('hex') !== 'f3a58edb2beb' ||
            firmware.subarray(0x100,0x120).some(Boolean) || firmware.readUInt16LE(0x2ef0) !== 0x5687 ||
            firmware.readUInt16LE(0x2e6) !== 0x3be) throw Error('Unexpected gain layout')
        // Boot-only trampoline in the unused initial contents of the MIDI ring.
        // Finish the existing copy, move the extra 2560 bytes beyond the header
        // segment and below 3000:0, then replay the displaced instructions.
        Buffer.from('ea0001000090','hex').copy(firmware,0x469)
        Buffer.from('f3a5b8602f8ec031ffb90005f3a58edb2bebea6f040000','hex').copy(firmware,0x100)
        const footer = Buffer.from('ct\x8a\x03\x38SLCT PARA TIME RATE CHOP SLCE GAIN','latin1')
        footer.copy(firmware,0x2ecc-footer.length)
        firmware[0x2edb]=0x26
        firmware[0x2eef]=7
        firmware.writeUInt16LE(0x81b8-0x6be0,0x2ef0)
        diskOs = Buffer.concat([firmware,extra])
        if (renderChops) {
            const renderer = assembleDiskPayload(nasm,'render-chops.asm',programOne ? ['-DREPEAT_RENDER','-DPROGRAM_ONE',...(jungle ? ['-DJUNGLE'] : []),...(jungleEnd ? ['-DJUNGLE_END'] : [])] : repeatRender ? ['-DREPEAT_RENDER'] : [])
            if (renderer.length !== (jungle ? 0x9d0 : 0x6c0) || firmware[0x120] !== 0) throw Error('Unexpected renderer layout')
            const field = firmware.indexOf('AUTO MRGE THRU STEP')
            if (field < 0) throw Error('Missing SLCE menu')
            firmware.write('REND', field+15, 'ascii')
            Buffer.from('f3a5b8602f8ec031ffb90005f3a5b8403f8ec031ffb96003f3a58edb2bebea6f040000','hex').copy(firmware,0x100)
            if (jungle) {
                if (firmware.subarray(0x123,0x200).some(Boolean)) throw Error('Unexpected boot ring')
                // CS is still zero here. Copy boot-only bytes before the MIDI ring is used.
                Buffer.from('be3001bf0009b968002ef3a58edb2bebea6f040000','hex').copy(firmware,0x11a)
                renderer.copy(firmware,0x130,0x900)
            }
            diskOs = Buffer.concat([firmware,extra,renderer.subarray(0,0x6c0)])
        }
        image.writeUIntLE(diskOs.length,entry+17,3)
    }
    // Default volume label displayed at startup, encoded in the Akai alphabet.
    if (variable8) Buffer.from('1d0115270f18120b180d0f0e','hex').copy(diskOs,0x644c) // S1K-ENHANCED
    diskOs.writeUInt16LE(version, 0x1c)
    // At boot, 040D copies the major version from 001E to 001D.
    if (release) diskOs[0x1e] = version >> 8
    image.writeUInt16LE(version, entry + 22)
    let offset = 0
    for (const block of blocks) {
        diskOs.copy(image, block * blockSize, offset, Math.min(offset + blockSize, diskOs.length))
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
