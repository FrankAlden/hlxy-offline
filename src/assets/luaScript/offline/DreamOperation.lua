-- Local UI wait guard. Settlement and replay protection remain in DreamTrial.
-- Never retry a purchase automatically; a timeout only releases the UI latch.
local G={}
local function clock()return os.time()end
local function clear(token)
 if G.pending~=token then return end
 G.pending=nil
 if token.timer and SchedulerCom then SchedulerCom:unscheduleScriptEntry(token.timer)end
 token.timer=nil
end
function G.busy()
 local t=G.pending
 if t and clock()-t.at>=20 then clear(t)end
 return G.pending~=nil
end
function G.validInfo(info)
 local function uint(x)return type(x)=='number'and x%1==0 and x>=0 end
 if not info or not uint(info.level)or info.level<1 or info.level>28
  or not uint(info.cardInstMax)or info.cardInstMax<12 or info.cardInstMax>60
  or not info.missions or #info.missions~=3 then return false end
 for i=1,3 do
  local m=info.missions[i];local seen={};local n=0
  if not m or not card_pworld_desc[m.missionID]or not m.list or #m.list~=6 then return false end
  for _,u in ipairs(m.list)do
   if not uint(u.pos)or u.pos<1 or u.pos>6 or seen[u.pos]
    or not uint(u.monsterID)or not uint(u.curHp)or not uint(u.maxHp)or u.curHp>u.maxHp then return false end
   seen[u.pos]=true
   if u.monsterID~=0 then if not card_monster_desc[u.monsterID]or u.maxHp<=0 then return false end;n=n+1
   elseif u.curHp~=0 or u.maxHp~=0 then return false end
  end
  if n==0 then return false end
 end
 return true
end
function G.send(req)
 if not Offline or Offline.online then return NetEngine:SendMsgToSvr(req)end
 local p=card_cs_pb;local cmd=req.msg2s.dream.cmd
 if cmd==p.DREAM_INFO or cmd==p.DREAM_TOP then return NetEngine:SendMsgToSvr(req)end
 if G.busy()then return false end
 local l=Offline.state and Offline.state.dreamTrial
 if l then
  if cmd==p.DREAM_SKIP then if l.pending or l.level>require('offline/DreamTrial').skipLimit(l)then return false end
  elseif not l.pending then return false end
 end
 local token={cmd=cmd,at=clock()};G.pending=token
 if SchedulerCom then
  token.timer=SchedulerCom:scheduleScriptFunc(function()clear(token)end,20,false)
 end
 local ok,result=pcall(NetEngine.SendMsgToSvr,NetEngine,req)
 if not ok or not result then clear(token)end
 if not ok then error(result,0)end
 return result
end
function G.accept(msg)
 if not require('offline/DreamTrial').accept(msg)then return false end
 local p=card_cs_pb;local body=msg.msg2c.dream;local cmd=body.cmd
 local token=G.pending
 if msg.eno~=0 then if token and token.cmd==cmd then clear(token)end;return false end
 if cmd==p.DREAM_INFO or cmd==p.DREAM_SKIP or cmd==p.DREAM_BUFF_ADD or cmd==p.DREAM_BUFF_FINISH then
  if not G.validInfo(body.info)then return false end
 elseif cmd==p.DREAM_ATK and not G.validInfo(body.atk.info)then return false end
 if token and token.cmd==cmd then clear(token)end
 return true
end
return G
