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


-- Boot the factory bank and exercise both programs with MIDI program changes.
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
at(15.9,function()
 assert((w(0x1c)==0x614 or w(0x1c)>=0x618 and w(0x1c)<=0x61b) and w(0x62f6)==2)
 local h=w(0x48e)*16
 assert(name(h+3)=="TEST PROGRAM" and name(h+303)=="SQUARE TEST ")
 assert(w(h+1)==150 and w(h+301)==450 and b(h+15)==0 and b(h+315)==1)
 local k=h+150
 assert(name(k+34)=="SINE        " and name(k+334)=="SQUARE      ")
 assert(name(h+603)=="SINE        " and name(h+753)=="SQUARE      ")
 assert(w(k+56)==600 and w(k+356)==750,"sample header links")
 local settings={[7]=0,[11]=50,[12]=5,[13]=70,[14]=0,[15]=45,[20]=5,[21]=60,[22]=0,[23]=30}
 if w(0x1c)==0x614 or w(0x1c)==0x61b then
  settings={[7]=0,[11]=50,[12]=10,[13]=90,[14]=40,[15]=45,[20]=10,[21]=63,[22]=40,[23]=30}
 end
 for i=0,149 do
  if i>15 then assert(b(h+i)==b(h+300+i),"header "..i) end
  if (i<34 or i>=46) and i~=56 and i~=57 then
   assert(b(k+300+i)==(settings[i] or b(k+i)),"keygroup "..i)
  end
 end
end)
local starts={}
tap=m.devices[":maincpu"].spaces.io:install_write_tap(0x4020,0x403f,"start",function(_,data)
 starts[#starts+1]=data
end)
for i=0,2 do
 local t=16+i
 local program=i%2
 at(t,function() if i>0 then send(0xc0,program) end end)
 at(t+.3,function() starts={} send(0x90,60,100) end)
 at(t+.45,function()
  assert(w(0x68b2)==program*300 and w(0x68b4)==program*300+150)
  assert(#starts==1 and starts[1]==4+4*program,"sample start")
  assert(b(0x62fc)==1,"layered programs")
  assert(w(0x6954)==252*program,"filter depth")
  send(0x80,60,64)
  if i==2 then print("PASS 6.2 factory programs, ADSR, filter and MIDI switching") end
 end)
end
do
 -- Firmware loads after the script starts. Schedule only after boot.
 at(19,function()
  if w(0x1c)~=0x614 and w(0x1c)<0x61a then return end
  send(0xc0,1)
  at(19.3,function() starts={} send(0x90,60,100) end)
  at(19.38,function() send(0x90,72,90) end)
  at(19.5,function()
   assert(#starts==1 and b(0x67fe)==0 and w(0x68b2)==300,"square legato")
   send(0x80,72,64,0x80,60,64)
  end)
  press(20,key(2,"Edit Prog / K"))
  press(20.35,key(4,"F5 / E"))
  press(20.7,key(6,"F7 / G"))
  at(21,function()
   assert(text(0x229,5)=="SH101" and text(0x23b,3)=="010",text(0x228,7))
  end)
  press(21.2,key(4,"F5 / E"))
  at(21.5,function() assert(text(0x228,7)=="[OFF  ]") end)
  press(21.7,key(7,"F8 / H"))
  at(22,function() starts={} send(0x90,60,100,0x90,72,90) end)
  at(22.15,function()
   assert(#starts==2 and b(0x67fe)==15,"square polyphony")
   print("PASS 6.2 square defaults to SH101 010 and can be switched off")
  end)
 end)
end
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
