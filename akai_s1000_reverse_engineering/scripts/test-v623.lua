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

local mode=key(4,"F5 / E")
for i=0,2 do press(17+i*.3,mode) end
at(17.87,function()
 if sh101() then
  assert(text(0x228,7)=="[SH101]" and text(0x23b,3)=="010")
  assert(text(0x244,16)=="Mono legato     ")
 else
  assert((ram:read_u16(0x1c)==0x617 or ram:read_u16(0x1c)==0x618) and text(0x22a,4)=="101 " and text(0x23c,3)=="010")
 end
end)
press(18,key(7,"F8 / H"))
local function byte(a) return ram:read_u8(a) end
local function word(a) return ram:read_u16(a) end
local starts,env1,env2,pitch,voice=0,0,0,{}
tap=m.devices[":maincpu"].spaces.io:install_write_tap(0x4000,0x53ff,"legato",function(port,data)
 local p=port&0xffe0
 if p==0x4020 then starts=starts+1 end
 if p==0x51a0 then env2=env2+1 end
 if p==0x51e0 then env1=env1+1 end
 if port<0x4400 and port&0xe0==0x40 and data>128 then pitch[#pitch+1]=data end
end)
local function check(t,n,key,target,...)
 local bytes={...}
 at(t,function()
  starts,env1,env2,pitch=0,0,0,{}
  send(table.unpack(bytes))
 end)
 at(t+.22,function()
  print(t,starts,env1,env2,#pitch,pitch[1],pitch[#pitch])
  assert(starts==n and env1==n and env2==n,"unexpected initialization")
  local count=0
  for i=0,15 do
   local v=0x6c76+i*216
   if byte(v+184)>0 then
    count=count+1
    assert(byte(v+11)==key,"wrong key")
    if n==1 then voice=v else assert(voice==v,"voice changed") end
   end
  end
  assert(count==(key and 1 or 0),"voice count "..count)
  if target then
   assert(pitch[#pitch]==target,"wrong pitch")
   if n==0 and #pitch>1 then
    for i=2,#pitch do assert((pitch[i]-pitch[i-1])*(target-pitch[1])>=0) end
   end
  end
 end)
end
check(18.4,1,60,4096,0x90,60,100)
check(18.8,0,72,8192,0x90,72,80)
check(19.2,0,60,4096,0x80,72,64)
check(19.6,0,nil,nil,0x90,60,0)
local header,poly
at(19.9,function()
 header=word(0x48e)*16+word(0x68b2)
 poly=byte(header+17)
 assert(poly>0 and byte(0x67fe)==0)
 local kg=word(0x48e)*16+word(0x68b4)
 ram:write_u8(kg+12,85)
 ram:write_u8(kg+20,90)
 ram:write_u8(kg+11,10)
end)
check(20,1,48,2048,0x90,48,100)
check(20.3,0,60,4096,0x90,60,90)
check(20.6,0,72,8192,0x90,72,80,0x80,60,64)
check(20.9,0,48,2048,0x90,72,0)
check(21.2,0,60,4096,0xb0,65,0,0x90,60,100)
check(21.5,0,nil,nil,0x80,48,64,0x80,60,64)
at(21.8,function()
 local kg=word(0x48e)*16+word(0x68b4)
 ram:write_u8(kg+15,80)
end)
check(22,1,60,4096,0xb0,65,127,0x90,60,100,0x90,72,90,0x80,72,64)
check(22.3,1,72,8192,0x80,60,64,0x90,72,90)
check(22.6,1,72,8192,0x90,72,100)
at(22.9,function() send(0x80,72,64) end)
press(24,key(6,"F7 / G"))
press(24.3,mode)
at(24.55,function() assert(sh101() and text(0x228,7)=="[OFF  ]" or text(0x22a,4)=="OFF ") end)
press(24.7,key(7,"F8 / H"))
at(25,function() send(0x90,60,100,0x90,72,100) end)
at(25.3,function()
 assert(byte(header+17)==poly and byte(0x67fe)==poly)
 local count=0
 for i=0,15 do if byte(0x6c76+i*216+184)>0 then count=count+1 end end
 assert(count==2)
 print("PASS 6.2 101 legato and polyphony restoration")
end)
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
