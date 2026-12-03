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
    if pc < 0xf9000 or pc >= 0xfa000 then
        print(("UNEXPECTED MIDI STORAGE ACCESS %04x PC=%05x"):format(offset, pc))
    end
end
s1000_cc_read_tap = program:install_read_tap(0x03d0, 0x03ef, "S1000 CC storage reads", check_controller_storage)
s1000_cc_write_tap = program:install_write_tap(0x03d0, 0x03ef, "S1000 CC storage writes", check_controller_storage)
print("Loaded MIDI fixture " .. input)
