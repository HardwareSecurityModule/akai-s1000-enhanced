-- S1K-ENHANCED 6.70 demo disk. Run 53 seconds on a disposable copy. Compare voice start writes in source frames.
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
local low={}
at(15,function() print("OS",w(28)) assert(w(28)==0x646) end)
press(16,9) press(19,8) press(25,10)
local t=26
local observed,goal
local count=0
at(25.6,function()
 cc20tap=io:install_write_tap(0x4000,0x4fff,"cc20",function(addr,val)
  local r=addr&0xff
  if r<32 then low[r]=val+(((addr>>8)&3)<<16)
  elseif r<64 and low[r-32] and goal and b(0x68bd)==goal then
    observed=(val+((addr>>8&15)<<16))*64+low[r-32]/4096-d(0x68c6)
  end
 end)
end)
local function check(ch,n,v,expected)
 at(t,function() observed=nil goal=n send(0xb0+ch,20,v) end)
 at(t+.05,function() send(0x90+ch,n,100) end)
 at(t+.11,function()
  assert(observed==expected,string.format("ch %d note %d cc %d observed %s expected %d",ch+1,n,v,tostring(observed),expected))
  count=count+1
  goal=nil
  send(0x80+ch,n,0)
 end)
 t=t+.18
end
for v=0,127 do
 check(2,60,v,62+76204*(127+99*v)//12700)
end
for _,v in ipairs({0,64,127}) do
 check(2,37,v,9983)
 check(0,60,v,22+169*(127+99*v)//12700)
end
at(t,function() print("PASS CC20",count) end)
local n=1
test=emu.add_machine_frame_notifier(function()
 local e=events[n]
 if not e or m.time:as_double()<e[1] then return end
 local ok,err=pcall(e[2]);if not ok then print("FAIL "..err) n=#events+1 return end
 n=n+1
end)
