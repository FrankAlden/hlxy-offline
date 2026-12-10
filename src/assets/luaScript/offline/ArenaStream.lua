-- Native PVP consumes complete rounds; the private calculator stays at most
-- three rounds ahead. No result/reward is public until the existing save commit.
local S={};local current
function S.new()
 assert(not current,'正在进行竞技场战斗')
 local s={rounds={},consumed=0};current=s
 function s:begin(header)self.header=header end
 function s:wait(round)
  local W=require('offline/TrustWork')
  while not self.entered or #self.rounds>=self.consumed+3 do
   assert(not self.aborted,'战斗已取消');W.pause()
  end
  assert(not self.aborted,'战斗已取消')
 end
 function s:publish(round)self.rounds[#self.rounds+1]=round end
 function s:complete()self.calculationDone=true end
 function s:waitSettlement()
  while not self.allowSettle do
   assert(not self.aborted,'战斗已取消');require('offline/TrustWork').pause()
  end
 end
 return s
end
function S.current()return current end
function S.clear(s)if current==s then current=nil end end
function S.prefetch(s)
 if current~=s or not s.entered or s.aborted then return end
 local F=Fightsystem;local f=F.pvpMsgResult
 if not f or f.array~=s.header.array and not s.committed then return end
 if not require('offline/LocalArenaUI').prepareOpening()then return end
 local n=#f.rounds+1
 if s.rounds[n]and require('offline/LocalArenaUI').prepareRound(s.rounds[n])then
  local copy=F.PVP_CopyFightResult({rounds={s.rounds[n]}}).rounds[1]
  F.PreprocessFightRounds({copy});f.rounds[n]=copy
 end
end
function S.gate()
 local s=current
 if not s or not s.entered then return false end
 local F=Fightsystem;local n=F.curRound or 1
 -- Skip still waits for the real terminal result and the successful disk save.
 if g_skipPlaySkill then s.consumed=30;s.allowSettle=true;return not s.committed end
 s.consumed=n
 if s.calculationDone and n>#s.rounds then s.allowSettle=true end
 if not F.pvpMsgResult.rounds[n]then return not s.committed end
 return false
end
function S.lastSkill()
 local s=current
 if s and s.entered and(not s.committed or Fightsystem.curRound<#s.rounds)then return false end
 return nil
end
function S.commit(s,record)
 if current~=s or s.aborted then return false end
 s.committed=true;s.record=record
 local f=Fightsystem.pvpMsgResult
 if s.entered and f then
  for _,k in ipairs({'winnerCamp','hurtOutput','star','array','ladder'})do f[k]=record.battle[k]end
  -- All rounds may be required immediately by the existing skip button.
  if g_skipPlaySkill then f.rounds=Fightsystem.PVP_CopyFightResult(record.battle).rounds end
 end
 require('offline/LocalArenaUI').updateRecord(record)
 return true
end
function S.abort(s)
 if current~=s then return end
 s.aborted=true;current=nil
 require('offline/TrustWork').cancel()
 require('offline/LocalArenaUI').cancelPreparation()
 if s.entered and FightVedio and FightVedio.l_vedioReason==9002 then FightVedio.watchOver()end
end
return S
