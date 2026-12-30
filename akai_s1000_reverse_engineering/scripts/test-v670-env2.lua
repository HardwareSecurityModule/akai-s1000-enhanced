-- OS 6.70, disposable 2 MiB demo disk, run for 35 seconds.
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
at(15,function() print("OS",w(28)) assert(w(28)==0x646) end)
press(16,9) press(19,8) press(25,10)
local expected={{0,50,99,45},{99,49,0,24},{99,49,0,24},{10,63,40,30},{0,99,49,99},{99,49,0,24},{0,50,99,45}}
local step=0
local function show()
step=step+1
for i=1,4 do assert(b(0x3fb+i)==expected[step][i],"ENV2 case "..step.." stage "..i) end
if step==2 then assert(b(0x6961)==3) end
if step==3 then assert(b(0x6961)==255) end
if step==7 then print("PASS ENV2 ADSR") end
print("ADSR",b(0x3fc),b(0x3fd),b(0x3fe),b(0x3ff),"ENV1",w(0x6940),b(0x6961),"ENV2",w(0x6942),w(0x6944),b(0x694a),w(0x6946))
end
at(26,function() send(0x90,60,100) end)
at(26.3,show)
at(27,function() send(0x80,60,0,0xb0,107,127,108,64,109,0,110,32) end)
at(27.5,function() send(0x90,60,100) end)
at(27.8,show)
at(28,function() send(0x80,60,0,0xb0,102,127,103,64,104,0,105,32,106,64,74,50,75,127,76,64) end)
at(28.5,function() send(0x90,60,100) end)
at(28.8,show)
at(29,function() send(0x91,60,100) end)
at(29.3,show)
at(29.6,function() send(0x81,60,0) end)
at(30,function() send(0xb1,107,0,108,127,109,64,110,127) end)
at(30.5,function() send(0x91,65,100) end)
at(30.8,show)
at(31,function() send(0x90,64,100) end)
at(31.3,show)
at(32,function() send(0xb0,5,80,65,127,68,0) end)
at(32.4,function() send(0x90,75,100) end)
at(32.5,function() for i=0,15 do if w(0x3fac0+2*i)>0 then print("Glide",i,w(0x3fac0+2*i),w(0x3fae0+2*i)) end end end)
at(33,function() send(0x92,37,110) end)
at(33.4,show)
local n=1
test=emu.add_machine_frame_notifier(function()
 local e=events[n]
 if not e or m.time:as_double()<e[1] then return end
 local ok,err=pcall(e[2]);if not ok then print("FAIL "..err) n=#events+1 return end
 n=n+1
end)
