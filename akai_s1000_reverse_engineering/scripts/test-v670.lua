-- 6.70 physical PROG render, NO LOOPS and ONE SHOT. Disposable S1K-ENHANCED disk, 52 seconds.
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
press(16,9) press(19,8) press(25,10)
local function list()
 local h=w(0x48e)*16
 print("version",w(28),"bank",w(0x62f6),w(0x62f8))
 for i=0,w(0x62f8)-1 do
 local p=h+w(0xa8f6+2*(w(0x62f6)+i))
 print(i,p-h,b(p+19),d(p+30),d(p+34),d(p+38),b(p+83))
 if d(p+34)==76267 then ram:write_u8(0x646a,i) end
 end
end
press(26,0) at(26.3,list)
press(26.6,5) press(27,2) press(27.4,6) press(28,4)
press(28.5,3) press(29,5) press(29.5,7)
at(33,function() assert(w(0x62f6)==5 and w(0x62f8)==16) end)
press(33.4,8) press(34,10)
at(34.5,function() send(0xc2,0) end)

local low={}
local observed,goal
local count=0
at(34.7,function()
 cc20tap=io:install_write_tap(0x4000,0x4fff,"cc20",function(addr,val)
  local r=addr&0xff
  if r<32 then low[r]=val+(((addr>>8)&3)<<16)
  elseif r<64 and low[r-32] and goal and b(0x68bd)==goal then
    observed=(val+((addr>>8&15)<<16))*64+low[r-32]/4096-d(0x68c6)
  end
 end)
end)

local t=35
for mode=2,3 do
at(t,function() for i=0,10 do ram:write_u8(w(0x48e)*16+1950+150*i+19,mode) end end)
t=t+.1
for note=36,46 do
 for _,v in ipairs({0,64,127}) do
 at(t,function() observed=nil goal=note send(0xb2,20,v) end)
 at(t+.07,function() send(0x92,note,100) end)
 at(t+.14,function()
 local s=w(0x48e)*16+w(0x68b8)
 assert(w(0x68b8)>=1950 and b(0x68bd)==note and b(0x3b958)==128+v and d(s+38)==0)
 local a=(w(0x6822)+65536*b(0x6825))*64+(w(0x6820)+65536*(b(0x6824)&3))/4096-d(0x68c6)
 local expected=d(s+30)+(d(s+34)-1-d(s+30))*(127+99*v)//12700
 assert(b(s+19)==mode and a==expected and observed==expected,"start mismatch "..tostring(observed).." vs "..expected)
 count=count+1 goal=nil
 if note==37 then print("CC20",v,"start",a) end
 send(0x82,note,0)
 end)
 t=t+.22
 end
end
end
at(t,function() assert(count==66) print("PASS physical chops",count) end)
local n=1
test=emu.add_machine_frame_notifier(function()
 local e=events[n]
 if not e or m.time:as_double()<e[1] then return end
 local ok,err=pcall(e[2]);if not ok then print("FAIL "..err) n=#events+1 return end
 n=n+1
end)
