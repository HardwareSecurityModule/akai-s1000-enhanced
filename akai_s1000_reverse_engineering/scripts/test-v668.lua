-- Disposable 6.68 demo copy only. Run 43s with GLIDE_TEST=save, then 33s with GLIDE_TEST=reload on that copy.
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
local scenario=os.getenv("GLIDE_TEST")
if scenario=="save" then
at(15,function()print("OS",w(28)) m.video:snapshot() assert(w(28)==0x644)end)
press(16,9)
at(17,function()m.video:snapshot()end)
press(17.5,7)
press(19,8)
at(24,function()m.video:snapshot() print("loaded",w(0x62f6),w(0x62f8))end)
press(25,10)
at(26,function()m.video:snapshot()end)
local function show()
 local h=w(0x48e)*16
 for i=0,w(0x62f6)-1 do
 local p=h+w(0xa8f6+2*i)
 print(i,p-h,b(p+3),b(p+16)+1,b(p+42))
 if b(p+3)==22 then ram:write_u8(0x6466,i) end
 end
end
at(26.2,show)
local k=m.ioport.ports[":KEY2"].fields["Edit Prog / K"]
at(26.5,function()k:set_value(1)end)
at(26.65,function()k:clear_value()end)
local function snap()m.video:snapshot()print("sel",b(0x6466),w(0x645c))end
at(27,snap)
press(27.3,5)
at(27.7,snap)
press(28,7)
at(28.5,snap)
press(29.5,4)
at(30.3,function()assert(w(w(0x48e)*16+146)==0xc094)end)
at(31,snap)
press(31.5,9)
press(32,2)
at(33,snap)
press(33.4,8)
at(35,snap)
at(41,snap)
elseif scenario=="reload" then
at(15,function()print("OS",w(28)) m.video:snapshot() assert(w(28)==0x644)end)
press(16,9)
at(17,function()m.video:snapshot()end)

press(19,8)
at(24,function()m.video:snapshot() print("loaded",w(0x62f6),w(0x62f8))end)
press(25,10)
at(26,function()m.video:snapshot()end)
local function show()
 local h=w(0x48e)*16
 for i=0,w(0x62f6)-1 do
 local p=h+w(0xa8f6+2*i)
 print(i,p-h,b(p+3),b(p+16)+1,b(p+42))
 if b(p+3)==22 then ram:write_u8(0x6466,i) end
 end
end
at(26.2,show)
local k=m.ioport.ports[":KEY2"].fields["Edit Prog / K"]
at(26.5,function()k:set_value(1)end)
at(26.65,function()k:clear_value()end)
local function snap()m.video:snapshot()print("sel",b(0x6466),w(0x645c))end
at(27,snap)
press(27.3,5)
at(27.7,snap)
press(28,7)
at(28.5,snap)

at(28.8,function()
 local h=w(0x48e)*16
 assert(w(h+144)==0 and w(h+w(0xa8f8)+146)==0xc094)
 assert(w(0x645c)==0x0c02)
end)
press(29.3,10)
local starts=0
at(30,function()
 tap=io:install_write_tap(0x4020,0x403f,"voice",function()starts=starts+1 end)
 send(0x91,60,100)
end)
at(30.35,function()send(0x91,72,100)end)
at(30.55,function()print("starts",starts,b(0x6c76+11))assert(starts==1 and b(0x6c76+11)==72) end)
at(30.8,function()send(0x81,72,0)end)
at(31.2,function()assert(starts==1 and b(0x6c76+11)==60) print("PASS mono")end)
else error("choose save or reload on a disposable copy") end
local n=1
test=emu.add_machine_frame_notifier(function()
 local e=events[n]
 if not e or m.time:as_double()<e[1] then return end
 local ok,err=pcall(e[2]);if not ok then print("FAIL "..err) n=#events+1 return end
 n=n+1
end)
