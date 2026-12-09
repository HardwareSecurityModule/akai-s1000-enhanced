local machine = manager.machine
local cpu = machine.devices[":maincpu"]
local serial = cpu.spaces.internal_io
local ports = cpu.spaces.io
local program = cpu.spaces.program
local input = assert(machine.images[":mdin:midiin:midiinimg"].filename)

local function address()
    return (cpu.state.PS.value * 16 + cpu.state.PC.value) & 0xfffff
end

-- Taps stay alive for the duration of the emulated run.
s1000_midi_tap = serial:install_read_tap(0x20, 0x21, "S1000 MIDI test", function(_, data, mask)
    if machine.time:as_double() >= 10 and mask & 0xff ~= 0 then
        print(("MIDI RX %02x PC=%05x"):format(data & 0xff, address()))
    end
end)

local function voice_write(port, data, mask)
    if machine.time:as_double() >= 10 then
        print(("VOICE %04x %04x %04x PC=%05x"):format(port, data, mask, address()))
    end
end
s1000_itp_tap = ports:install_write_tap(0x4000, 0x4fff, "S1000 playback registers", voice_write)
s1000_flr_tap = ports:install_write_tap(0x5000, 0x5fff, "S1000 filter registers", voice_write)

local function check_controller_storage(offset)
    if machine.time:as_double() < 9 then return end
    local pc = address()
    if not ((pc >= 0xf9000 and pc < 0xfa000) or (pc >= 0x200 and pc < 0x3fc)) then
        print(("UNEXPECTED MIDI STORAGE ACCESS %04x PC=%05x"):format(offset, pc))
    end
end
s1000_cc_read_tap = program:install_read_tap(0x4a, 0xa9, "S1000 CC storage reads", check_controller_storage)
s1000_cc_write_tap = program:install_write_tap(0x4a, 0xa9, "S1000 CC storage writes", check_controller_storage)
s1000_envelope_tap = program:install_write_tap(0x3fc, 0x3ff, "S1000 envelope inputs", function(offset, data, mask)
    if machine.time:as_double() < 10 then return end
    if mask & 0xff ~= 0 then
        print(("ENVELOPE %d %d"):format(offset - 0x3fc, data & 0xff))
    end
    if mask & 0xff00 ~= 0 then
        print(("ENVELOPE %d %d"):format(offset - 0x3fc + 1, data >> 8))
    end
end)
print("Loaded MIDI fixture " .. input)
