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
local function text(a,n)
 local s=""
 for i=0,n-1 do s=s..string.char(ram:read_u8(a+i)) end
 return s
end


-- Boot the factory bank and exercise both programs without program changes.
local function w(a) return ram:read_u16(a) end
local function b(a) return ram:read_u8(a) end
local function name(a)
 local s=""
 for i=0,11 do
  local c=b(a+i)+1
  s=s..("0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ"):sub(c,c)
 end
 return s
end
local starts={}
tap=m.devices[":maincpu"].spaces.io:install_write_tap(0x4020,0x403f,"start",function(_,data)
 starts[#starts+1]=data
end)
at(16,function()
 local h=w(0x48e)*16
 print(w(0x1c),b(0x62fc),b(0x6386),w(h+15),w(h+315))
 assert((w(0x1c)==0x61c or w(0x1c)==0x61e) and w(h+15)==0 and w(h+315)==256)
 assert(name(h+3)=="TEST PROGRAM" and name(h+303)=="SQUARE TEST ")
 starts={}
 send(0x91,60,100)
end)
at(16.25,function()
 print(#starts,starts[1],w(0x68b2),b(0x67fe))
 assert(#starts==1 and starts[1]==8 and w(0x68b2)==300 and b(0x67fe)==0)
 send(0x91,72,90)
end)
at(16.5,function()
 assert(#starts==1 and b(0x6c76+11)==72)
 send(0x90,60,100)
end)
at(16.75,function()
 assert(#starts==2 and starts[2]==4 and w(0x68b2)==0)
 send(0x81,72,64)
end)
at(17,function()
 assert(b(0x6c76+11)==60 and #starts==2)
 send(0x92,48,100)
end)
at(17.25,function()
 assert(#starts==2)
 send(0x80,60,64,0x81,60,64,0x82,48,64)
 print("PASS 6.28 program 1 channel 2 SH101, simultaneous channel 1 sine, channel 3 silent")
end)
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
