-- Boot a disposable copy of the 6.10 disk with the stock 4.40 BIOS.
local m = manager.machine
local cpu = m.devices[":maincpu"]
local ram = cpu.spaces.program
local function send(...)
    local head = ram:read_u16(0x62c0)
    for _, b in ipairs({...}) do
        ram:write_u8(head, b)
        head = (head & 0xff00) | ((head + 1) & 0xff)
    end
    ram:write_u16(0x62c0, head)
end
local step = 0
local kg, current, target, rate
local function word(a) return ram:read_u16(a) end
local function note(key) send(0x90,key,64) end
local function cc(id,val) send(0xb0,id,val) end
local function off(key) send(0x80,key,0) end
local function coeff(i) return word(0xf690+0xc870+2*math.max(0,math.min(i,255))) end
local events = {}
local function at(fn) events[#events+1] = fn end
filtertap = cpu.spaces.io:install_write_tap(0x51a0,0x51df,"filter",function(port,data)
    if port < 0x51c0 then current = data else target = data end
end)
ratetap = cpu.spaces.io:install_write_tap(0x5080,0x509f,"rate",function(_,data)
    if data ~= 0 and data ~= 12000 and not rate then rate = data end
end)
at(function()
    assert((word(0x1c)==0x60a or (word(0x1c)>=0x614 and word(0x1c)<=0x61b)) and ram:read_u8(0x1e) == 6)
    send(0xb1,106,0,0xb1,75,127,0xb1,76,127)
    note(52)
end)
at(function()
    kg = word(0x48e)*16+word(0x68b4)
    assert(ram:read_u8(kg+7)==99 and ram:read_u8(kg+11)==0)
    off(52)
    ram:write_u8(kg+8,12)
    ram:write_u8(kg+11,10)
    ram:write_u8(kg+12,50)
    ram:write_u8(kg+20,90)
    cc(74,64)
end)
at(function() rate = nil note(76) end)
at(function()
    print("PANEL",word(0x695c),word(0x6954),current,target,rate,word(0x6816))
    assert(word(0x695c)==148 and word(0x6954)==52)
    assert(current==coeff(148) and target==(coeff(200)&0xfffe))
    assert(rate==word(0x6030+2*39))
    cc(74,70)
end)
at(function()
    print("HELD",current,target)
    assert(current==coeff(160) and target==(coeff(212)&0xfffe))
    off(76)
    cc(74,64)
    cc(102,64)
    cc(20,64)
    cc(103,40)
    cc(104,50)
    cc(105,60)
end)
for _,v in ipairs({{0,52,61},{0,64,49},{0,76,37},{64,52,49},{64,76,49},
    {127,52,37},{127,64,49},{127,76,61},{32,76,43},{96,76,55}}) do
    at(function()
        rate = nil
        cc(106,v[1])
        note(v[2])
    end)
    at(function()
        -- The emulator's test program applies an extra 10 attack steps at 13E28.
        local expected = word(0x6030+2*(99-10-v[3]))
        print("TRACK",v[1],v[2],rate,expected)
        assert(rate==expected and word(0x6816)==expected)
        assert(ram:read_u8(0x5a)==192 and word(0x6954)==52)
        for i,value in ipairs({64,40,50,60}) do
            assert(ram:read_u8(0x3fb+i)==value*99//127)
        end
        off(v[2])
    end)
end
-- Controller isolation, clipping, then a full pass around the MIDI ring.
for _,v in ipairs({
    {75,64,148,0}, {75,127,148,252}, {76,0,75,252},
    {75,0,75,-256}, {76,127,172,-256}, {75,64,172,0}, {76,64,124,0}
}) do
    at(function() cc(v[1],v[2]) note(76) end)
    at(function()
        assert(word(0x695c)==v[3] and word(0x6954)==(v[4]&0xffff))
        assert(target==(coeff(v[3]+v[4])&0xfffe))
        off(76)
    end)
end
for _,v in ipairs({{127,127,0},{0,0,99}}) do
    at(function()
        rate = nil
        cc(102,v[1]) cc(106,v[2]) note(88)
    end)
    at(function()
        assert(word(0x6816)==word(0x6030+2*v[3]))
        off(88)
    end)
end
test469 = emu.add_machine_frame_notifier(function()
    if step >= #events or m.time:as_double() < 16 + step * 0.2 then return end
    step = step + 1
    local ok,err = pcall(events[step])
    if not ok then print("FAIL",step,err) step = #events
    elseif step == #events then print("PASS 6.1 controller regression") end
end)
