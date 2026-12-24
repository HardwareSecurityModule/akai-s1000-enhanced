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

local mono = false
local updated = false
local f3=key(2,"F3 / C")
local f4=key(3,"F4 / D")
local f7=key(6,"F7 / G")
local f8=key(7,"F8 / H")
local observed={up={},down={},off={},on={},same={},isolated={},fast={}}
local active
local ports=m.devices[":maincpu"].spaces.io
tap=ports:install_write_tap(0x4040,0x435f,"pitch",function(port,data)
 if active and port&0xe0==0x40 and data>128 then
  local list=observed[active]
  list[port&0xff]=list[port&0xff] or {}
  local slot=list[port&0xff]
  if #slot==0 or slot[#slot][1]~=data then table.insert(slot,{data,m.time:as_double()}) end
 end
end)
at(15.9,function()
 mono=ram:read_u16(0x1c)==0x614 or ram:read_u16(0x1c)>=0x617 and ram:read_u16(0x1c)<=0x61e
 updated=mono or ram:read_u16(0x1c)==0x616
end)
local function control(k,alt) return {set_value=function(_,v) (updated and alt or k):set_value(v) end,clear_value=function() (updated and alt or k):clear_value() end} end
local function settings()
 if not updated then return text(0x216,8) end
 if sh101() then return (text(0x229,5)=="SH101" and "SH101" or text(0x229,4)).." "..text(0x23b,3) end
 return text(0x22a,4).." "..text(0x23c,3)
end
local plus=control(f3,f4)
local mode=control(f4,key(4,"F5 / E"))
press(16,key(2,"Edit Prog / K"))
press(16.35,key(4,"F5 / E"))
press(16.7,f7)
at(16.9,function()
 assert(updated or ram:read_u16(0x1c)==0x615)
 assert(ram:read_u16(0x645c)==0x0c02)
 assert(settings()==("OFF  01"..(mono and "0" or "6")),text(0x216,8))
end)
for i=0,5 do press(17.1+i*0.3,plus) end
press(19,mode)
at(19.2,function()
 assert(settings()==("ON   07"..(mono and "0" or "6")),text(0x216,8))
end)
local function longest(name,first,last)
  local best={}
  -- CC68 normal sends two opposite slides. The released setup voice can
  -- have more pitch writes than the held note. Identify the latter by source.
  for _,v in pairs(observed[name]) do
   if #v>#best and (name~="CC68 normal" or v[1][1]==first) then best=v end
  end
  assert(#best>0 and best[1][1]==first and best[#best][1]==last,("endpoints %s %d"):format(name,#best))
  if first==last then assert(#best==1,name.." unexpected glide")
  else
   for i=2,#best do assert((best[i][1]-best[i-1][1])*(last-first)>0,name.." reversed") end
  end
  return best[#best][2]-best[1][2]
end
press(19.4,mode)
at(19.65,function() assert(settings()==("AUTO 07"..(mono and "0" or "6"))) end)
press(19.8,mode)
at(19.99,function() assert(settings()==(sh101() and "SH101 070" or mono and "101  070" or "OFF  076")) end)
local extra={}
function extra:set_value(v) if mono then mode:set_value(v) end end
function extra:clear_value() if mono then mode:clear_value() end end
press(20.02,extra)
press(20.25,mode)
press(20.5,mode)
press(20.8,f8)
local function check(t,name,first,last,...)
 local bytes={...}
 at(t,function()
  observed[name]={}
  active=name
  send(table.unpack(bytes))
 end)
 at(t+0.32,function()
  local duration=longest(name,first,last)
  print(name,duration)
  active=nil
 end)
end
local A,B,C=4096,8192,2048
check(21.1,"first",A,A,0xb0,5,20,0xb0,105,110,0x90,60,100)
check(21.5,"overlap",A,B,0x90,72,100)
check(21.9,"fallback",A,C,0x80,72,64,0x90,48,100)
check(22.3,"release tails",B,B,0x80,60,64,0x90,48,0,0x90,72,100)
check(22.7,"repeated",B,B,0x90,72,100)
check(23.1,"pedal",A,A,0xb0,64,127,0x80,72,64,0x90,60,100)
check(23.5,"all notes off",B,B,0xb0,64,0,0xb0,123,0,0x90,72,100)
check(23.9,"CC65 disabled",A,A,0xb0,65,63,0x90,60,100)
check(24.3,"CC68 normal",C,A,0xb0,123,0,0xb0,65,64,0xb0,68,63,0x90,48,100,0x80,48,64,0x90,60,100)
check(24.7,"CC68 separated",B,B,0xb0,68,64,0x90,60,0,0x90,72,100)
check(25.1,"CC68 overlap",B,A,0x90,60,100)
check(25.5,"channel isolation",C,C,0xb0,123,0,0xb1,68,0,0x91,72,100,0x90,48,100)
at(26,function() print("PASS 6.2 AUTO") end)
local index=1
test=emu.add_machine_frame_notifier(function()
 local event=events[index]
 if not event or m.time:as_double()<event[1] then return end
 local ok,err=pcall(event[2])
 if not ok then print("FAIL "..err); index=#events+1; return end
 index=index+1
end)
