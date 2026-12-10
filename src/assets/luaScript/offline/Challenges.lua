-- The original ENTER_FIGHT protocol has no challenge ID. The original sender
-- attaches a local envelope; committed serials/results remain in the save.
-- A new button action gets a new serial, a resend retains its envelope.
local C={}
local bindings=setmetatable({},{__mode='k'})
local issued,played,pending=0,{},nil
local playedSerial
local function current(O)
 local serial=O.state.fightSerial or 0
 if playedSerial~=serial then played={};playedSerial=serial end
end
function C.fingerprint(q)
  local a={q.missionID,q.fightCount,q.cardArray.leaderInst,q.isDelegate}
  for _,m in ipairs(q.cardArray.members)do
    a[#a+1]=m.instID;a[#a+1]=m.arrayPos
  end
  if require('offline/WorldBoss').isBoss(q.missionID)then a[#a+1]=q.bossInfo.continueType end
  if require('offline/TowerMaterials').isTower(q.missionID)then a[#a+1]=q.towerMission.continueType end
  if require('offline/LocalGuild').isMission(q.missionID)then a[#a+1]=q.guildMission.continueType end
  if require('offline/GuildNine').isMission(q.missionID)then a[#a+1]=q.guildBoss.continueType end
  return table.concat(a,':')
end
function C.attach(O,req,serial)
  if bindings[req]then return bindings[req].serial end
  if not O.state then O.init()end
  local q=req.msg2s.enterFight;local run=O.state.fight
  if not serial then
    if require('offline/DreamTrial').isMission(q.missionID)or require('offline/GuildNine').isMission(q.missionID)or require('offline/LocalGuild').isMission(q.missionID)or require('offline/EliteTower').isElite(q.missionID)or q.fightCount==require('offline/Fairyland').first(q.missionID)then
      issued=math.max(issued,O.state.fightSerial or 0,run and run.serial or 0)+1
      serial=issued
    else
      assert(run and run.id==q.missionID,'没有可继续的挑战，请返回重新出战')
      serial=run.serial
    end
  end
  assert(type(serial)=='number' and serial%1==0 and serial>0 and serial<=4294967295,'挑战编号无效')
  local epoch,revision
  if require('offline/WorldBoss').isBoss(q.missionID)then epoch,revision=require('offline/WorldBoss').identity(O.state,q.missionID)end
  local dreamDay,dreamRevision
  if require('offline/DreamTrial').isMission(q.missionID)then dreamDay,dreamRevision=require('offline/DreamTrial').binding(O)end
  bindings[req]={dreamDay=dreamDay,dreamRevision=dreamRevision,serial=serial,stage=q.fightCount,fingerprint=C.fingerprint(q),bossEpoch=epoch,bossRevision=revision}
  return serial
end
function C.get(req)
  local bound=bindings[req]
  if bound then assert(bound.fingerprint==C.fingerprint(req.msg2s.enterFight),'挑战请求内容已改变')end
  return bound
end
function C.busy()return pending~=nil end
function C.submit(O,req)
  current(O)
  assert(not pending,'正在等待战斗结果')
  C.attach(O,req)
  local bound=bindings[req];local key=bound.serial..':'..bound.stage
  -- A duplicated next-wave sender call after playback must not create a new
  -- wait lock for a response which the delivery layer has already consumed.
  if bound.stage>1 and bound.stage~=require('offline/Fairyland').first(req.msg2s.enterFight.missionID) and (played[key] or (O.deliveredBattles and O.deliveredBattles[key]))then
    if Fightsystem then Fightsystem.bSendFightMsg=false end
    return false -- Keep auto/retry mode and scene state on a harmless duplicate.
  end
  pending=bound;return true
end
function C.release(req)
  -- A delayed failure belonging to an old request must not unlock a new one.
  if req and pending and bindings[req]~=pending then return end
  pending=nil
  if ConfigTeam then ConfigTeam.bClickFight=false end
  -- v93: 特殊金身挑战（FeatureID=13）这类"非第 1 波进入"的活动关，结果走
  --      ConfigTeam.OnFightResult，不经过 FightArrayLogic.OnFightResult 的复位，
  --      所以这里也要把"出战"点击标志放掉，否则打完一次要退出重进才能再打。
  if FightArrayLogic and Fightsystem and (require('offline/LocalGuild').isMission(Fightsystem.CurrentMissionId)
    or require('offline/DreamTrial').isMission(Fightsystem.CurrentMissionId)
    or require('offline/Fairyland').isMission(Fightsystem.CurrentMissionId)
    or require('offline/EliteTower').isElite(Fightsystem.CurrentMissionId)
    or require('offline/ActivityMissions').isDelayedEntry(Fightsystem.CurrentMissionId))then
    FightArrayLogic.bClickFight=false
  end
  if Fightsystem then
    Fightsystem.bSendFightMsg=false;Fightsystem.bRetryFight=false
    Fightsystem.bTrusteeshipFight=false;Fightsystem.bWaitTrustResult=false
  end
end
function C.onLogin(O)
  pending=nil;played={};playedSerial=O.state.fightSerial or 0
  local run=O.state.fight
  if run and run.serial then
    for stage in pairs(run.results or {})do played[run.serial..':'..stage]=true end
  end
end
function C.accept(O,msg)
  current(O)
  local key=O.battleMessageKeys and O.battleMessageKeys[msg]
  if not key then return true end -- Other original PVE consumers / host fixtures.
  local serial,stage=key:match('^(%d+):(%d+)$');serial=tonumber(serial);stage=tonumber(stage)
  local latest=O.state.fightSerial or 0
  if played[key] or serial<latest or (pending and (serial~=pending.serial or stage~=pending.stage))then return false end
  played[key]=true
  if pending and serial==pending.serial and stage==pending.stage then pending=nil end
  return true
end
local function guarded(fn,...)
  local args={...}
  local ok,result=xpcall(function()return fn(unpack(args))end,debug.traceback)
  if not ok then C.release();error(result)end
  return result
end
function C.installFight(F)
  local send,result,unusual=F.SendStartFightMsg_PVE_COMMON,F.PVE_OnFightResult,F.OnFightUnusual
  F.SendStartFightMsg_PVE_COMMON=function(...)
    if C.busy() or F.bSendFightMsg then return end
    return guarded(send,...)
  end
  local boss=F.SendStartFightMsg_PVE_BOSS
  if boss then F.SendStartFightMsg_PVE_BOSS=function(...)
    if C.busy()or F.bSendFightMsg then return end
    return guarded(boss,...)
  end end
  local tower=F.SendStartFightMsg_PVE_Tower
  if tower then F.SendStartFightMsg_PVE_Tower=function(...)
    if C.busy()or F.bSendFightMsg then return end
    return guarded(tower,...)
  end end
  local dream=F.SendStartFightMsg_PVE_Dream
  if dream then F.SendStartFightMsg_PVE_Dream=function(...)
    if C.busy()or F.bSendFightMsg then return end
    return guarded(dream,...)
  end end
  F.PVE_OnFightResult=function(msg)
    if not require('offline/Trustee').accept(msg)or not C.accept(Offline,msg)then return end
    return guarded(result,msg)
  end
  F.OnFightUnusual=function(msg)
    if msg.eno~=0 then C.release()end
    return guarded(unusual,msg)
  end
end
function C.installTeam(T)
  local fight=T.Fighting
  T.Fighting=function(...)
    if C.busy()then return end
    return guarded(fight,...)
  end
end
return C

