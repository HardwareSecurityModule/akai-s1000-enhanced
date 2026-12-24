local m=manager.machine
local ram=m.devices[":maincpu"].spaces.program
local function key(port,name) return m.ioport.ports[":KEY"..port].fields[name] end
local events={}
local function at(t,action) events[#events+1]={t,action} end
local function press(t,k)
 at(t,function() k:set_value(1) end)
 at(t+0.12,function() k:clear_value() end)
end
local function send(...)
 local head=ram:read_u16(0x62c0)
 for _,b in ipairs({...}) do
  ram:write_u8(head,b)
  head=(head&0xff00)|((head+1)&0xff)
 end
 ram:write_u16(0x62c0,head)
end
-- Verify routing on both channels, then exercise the OUTPUT page.
local function w(a) return ram:read_u16(a) end
local function b(a) return ram:read_u8(a) end
local header
local writes={}
local starts=0
tap=m.devices[":maincpu"].spaces.io:install_write_tap(0x5060,0x507f,"send",function(port,data)
 writes[port]=data
end)
tap2=m.devices[":maincpu"].spaces.io:install_write_tap(0x4020,0x403f,"starts",function() starts=starts+1 end)
for i,raw in ipairs({1,51,0}) do
 local t=13.5+i*.55
 at(t,function()
  header=w(0x48e)*16
  assert(w(0x1c)==0x61e)
  ram:write_u8(header+56,raw)
  send(0x90,60,100)
 end)
 at(t+.15,function()
  assert(w(0x6936)>>13==({7,4,0})[i],"program send")
  send(0x80,60,0)
 end)
end
at(16,function()
 header=w(0x48e)*16
 print("boot",w(0x1c),b(header+56),w(0x1cb2))
 starts=0
 send(0x90,60,100,0x91,60,100)
end)
local base
at(16.3,function()
 print("initial",starts,writes[0x5060],writes[0x5064])
 assert(starts==2)
 base=writes[0x5060]
 assert(base>>13==0)
 send(0xb1,91,127)
end)
for i=0,7 do
 at(16.5+i*.18,function() send(0xb0,91,i==7 and 127 or i*16) end)
 at(16.6+i*.18,function()
  print(i,writes[0x5060],writes[0x5064])
  assert(writes[0x5060]==(base|(i<<13)) and writes[0x5064]>>13==7)
  assert(w(0x6c76+0x84)==writes[0x5060] and starts==2)
 end)
end
at(18.1,function() send(0x80,60,64,0x81,60,64,0xb0,91,64) end)
at(19,function() send(0x90,60,100) end)
at(19.2,function()
 print("new note",w(0x6936))
 assert(w(0x6936)>>13==4)
 send(0x80,60,64)
end)
press(20,key(2,"Edit Prog / K"))
press(20.4,key(3,"F4 / D"))
local function dump()
 print("panel",("%x"):format(w(0x645c)),b(0x645e),b(0x645f),b(header+56),("%x"):format(w(0x6294)))
end
at(20.7,dump)
at(20.9,function() ram:write_u8(0x645e,7) ram:write_u8(0x645f,2) ram:write_u8(0x62c5,1) end)
at(21.2,function() dump() assert(b(header+56)==2) end)
at(21.4,function() ram:write_u8(0x62c5,49) end)
at(21.7,function() dump() assert(b(header+56)==51) end)
at(21.9,function() ram:write_u8(0x62c5,60) end)
at(22.2,function() dump() assert(b(header+56)==1,"maximum") end)
at(22.4,function() ram:write_u8(0x62c5,255) end)
at(22.6,function() dump() assert(b(header+56)==100,"99") end)
at(22.8,function() ram:write_u8(0x62c5,150) end)
at(23,function() dump() assert(b(header+56)==0,"minimum") print("PASS 6.3 EFCT OUT and CC91") end)
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
