-- Run with a disposable 6.44 disk, 23 seconds. Check dry and send layers.
local m=manager.machine
local cpu=m.devices[":maincpu"]
local io=cpu.spaces.io
local ram=cpu.spaces.program
local events={}
local function at(t,f) events[#events+1]={t,f} end
local function send(...)
 local head=ram:read_u16(0x62c0)
 for _,v in ipairs({...}) do ram:write_u8(head,v) head=(head&0xff00)|((head+1)&255) end
 ram:write_u16(0x62c0,head)
end
local function b(a) return ram:read_u8(a) end
local voice=0x6c76
local function press(t,n)
 local k=n==10 and m.ioport.ports[":KEY0"].fields["Select Prog / I"] or n==9 and m.ioport.ports[":KEY4"].fields["Disk / M"] or n==0 and m.ioport.ports[":KEY1"].fields["Edit Sample / J"] or m.ioport.ports[":KEY"..(n-1)].fields["F"..n.." / "..string.char(64+n)]
 at(t,function() k:set_value(1) end)
 at(t+.12,function() k:clear_value() end)
end

local function title()
 local msg=""
 for i=0,20 do msg=msg..string.char(b(0x2e2e+i)) end
 return msg
end
local function w(a) return ram:read_u16(a) end
local function d(a) return ram:read_u32(a) end
local function position(v)
 local a=io:read_u16(0x4000+v*2)|((io:read_u16(0x40e8)&3)<<16)
 return io:read_u16(0x4020+v*2)*64+a/4096
end
local dry,wet=0x6c76,0x6c76+432
local base,top
local function check(level)
 assert(w(dry+172)==base and w(dry+130)>0 and b(dry+133)==15,"dry changed")
 assert(w(wet+130)==0 and b(wet+133)==(level==0 and 7 or 23),"wet routing")
 if level>0 then assert(w(wet+172)==base+level-127,"gain "..w(wet+172)) end
 print("level",level,io:read_u16(0x5184),io:read_u16(0x5180))
end
for i,v in ipairs({0,51,1}) do
 local t=14+i*.6
 at(t,function() assert(w(28)==0x62c) ram:write_u8(w(0x48e)*16+600+56,v) send(0x90,60,100) end)
 at(t+.2,function() base=w(dry+172) check(({0,64,127})[i]) send(0x80,60,0) end)
end
at(16.5,function() send(0x90,60,100) end)
for i,v in ipairs({0,16,64,96,127,0,127,1,127}) do
 at(17+i*.4,function() send(0xb0,91,v) end)
 at(17.15+i*.4,function() check(v) end)
end
at(21,function() send(0xb1,91,0) end)
at(21.2,function() check(127) print("PASS 6.44 Output 8 and CC91") end)
local n=1
test=emu.add_machine_frame_notifier(function()
 local e=events[n]
 if not e or m.time:as_double()<e[1] then return end
 local ok,err=pcall(e[2]);if not ok then print("FAIL "..err) n=#events+1 return end
 n=n+1
end)
