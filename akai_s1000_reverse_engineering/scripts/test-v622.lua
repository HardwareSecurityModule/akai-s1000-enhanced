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
local function sh101() return ram:read_u16(0x1c)==0x614 or ram:read_u16(0x1c)>=0x619 end
local function text(a,n)
 local s=""
 for i=0,n-1 do s=s..string.char(ram:read_u8(a+i)) end
 return s
end


press(16,key(2,"Edit Prog / K"))
press(16.35,key(4,"F5 / E"))
press(16.7,key(6,"F7 / G"))

-- Feed the two dial ports through the emulated encoder IRQs.
local function wheel(t,i,val)
 at(t,function() m.ioport.ports[":DIAL"..i].fields[i==1 and "Cursor" or "Data"]:set_value(val) end)
end
local mono=false
at(16.88,function() mono=ram:read_u16(0x1c)==0x614 or ram:read_u16(0x1c)>=0x617 and ram:read_u16(0x1c)<=0x61e end)
local function expect(t,mode,time)
 at(t,function()
  assert((mono or ram:read_u16(0x1c)==0x616) and ram:read_u16(0x645c)==0x0c02)
  if mono then
   time=time:gsub("016","010"):gsub("017","011"):gsub("006","000")
   if t==22.4 then mode="[101 ]" end
   if t==23 then mode="[ON  ]" end
  end
  if sh101() then
   mode=mode:sub(1,5).." "..mode:sub(6)
   mode=mode:gsub("101  ","SH101")
   time=time:sub(1,5).." "..time:sub(6)
   assert(text(0x228,7)==mode,text(0x228,7))
   assert(text(0x23a,7)==time,text(0x23a,7))
   return
  end
  assert(text(0x229,6)==mode,text(0x229,6))
  assert(text(0x23b,6)==time,text(0x23b,6))
 end)
end
expect(16.9," OFF  ","[016 ]")
wheel(17,1,192)
wheel(17.3,1,128)
expect(17.5,"[OFF ]"," 016  ")
wheel(17.6,2,64)
expect(17.8,"[ON  ]"," 016  ")
wheel(17.9,2,192)
wheel(18.2,2,64)
expect(18.4,"[AUTO]"," 016  ")
wheel(18.5,1,192)
wheel(18.8,1,64)
wheel(19.1,2,192)
wheel(19.4,2,64)
expect(19.6," AUTO ","[017 ]")
wheel(19.7,2,0)
wheel(19.9,2,128)
expect(20.1," AUTO ","[016 ]")
local function button(t,n)
 press(t,key(n-1,"F"..n.." / "..string.char(64+n)))
end
button(20.2,1)
expect(20.4," AUTO ","[006 ]")
button(20.5,1)
expect(20.7," AUTO ","[000 ]")
button(20.8,2)
button(21.1,3)
button(21.4,4)
expect(21.6," AUTO ","[011 ]")
at(21.7,function() ram:write_u8(0x62c5,120) end)
button(21.9,4)
expect(22.1," AUTO ","[127 ]")
button(22.2,5)
expect(22.4,"[OFF ]"," 127  ")
button(22.5,5)
button(22.8,5)
expect(23,"[AUTO]"," 127  ")
at(23.1,function() if mono then ram:write_u8(0x62c5,1) return end m.screens[":screen"]:snapshot("glide622-check.png") end)
at(23.3,function() if mono then assert(text(sh101() and 0x229 or 0x22a,4)=="AUTO") ram:write_u8(0x62c5,1) end end)
at(23.5,function() if mono then assert(sh101() and text(0x228,7)=="[SH101]" or text(0x22a,4)=="101 ") ram:write_u8(0x62c5,255) end end)
at(23.7,function() if mono then assert(text(sh101() and 0x229 or 0x22a,4)=="AUTO") end end)
button(23.8,8)
at(24.05,function()
 assert(ram:read_u16(0x645c)==0x302)
 print("PASS 6.2 wheels, signed time limits, soft keys and BACK")
end)
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
