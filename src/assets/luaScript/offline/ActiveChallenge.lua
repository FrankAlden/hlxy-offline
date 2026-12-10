-- ActiveChallenge: "开启新一轮挑战" — restore the PERIODIC challenge counts of the
-- player-selected, already-open stages. Uses the unified Period round identity for
-- dedup/receipts; never opens an unqualified stage; never touches the natural day,
-- account-level free-sweep counts, granted rewards, or the stage's unlimited status.
local AC={version=1}
local Period=require('offline/Period')
require('restable/card_pworld_desc')
local function finite(d)return d and d.PlayLimit and d.PlayLimit>=0 end
local function open(state,id)
  local d=card_pworld_desc[id]
  if not finite(d) then return false end            -- unlimited stays unlimited; not touched
  if d.OpenLevel and (state.role.level or 0)<d.OpenLevel then return false end
  return state.cleared[tostring(id)]and true or false -- only already-reached stages
end
function AC.newFightRound(O, missionIDs)
  assert(type(missionIDs)=='table' and #missionIDs>0,'请选择要开启新轮的关卡')
  local round=Period.nextRound(O)
  local S=require('offline/Sweeps');S.refresh(O)
  local daily=O.state.sweeps.daily
  assert(daily and type(daily.missions)=='table','扫荡周期记录无效')
  local affected={}
  for _,id in ipairs(missionIDs)do
    assert(type(id)=='number' and id%1==0 and id>0,'关卡编号无效')
    if open(O.state,id) then
      daily.missions[tostring(id)]=0
      affected[#affected+1]=id
    end
  end
  assert(#affected>0,'所选关卡均需已通关且满足等级/前置条件')
  Period.markStep(O,'sweep-round:'..round,round)
  O.save()
  return {round=round,missions=affected}
end
-- "开启新一轮挑战" for 造化仙境: enter the NEXT legal open window of the given
-- mission. The forced window start is persisted per mission (survives restart), is
-- used by F.remaining/F.gate, never changes the real clock or other modes, and does
-- not touch an already-started challenge's window. Unparseable windows are rejected.
function AC.newFairylandRound(O, missionID)
  local F=require('offline/Fairyland')
  assert(F.isMission(missionID),'非造化仙境关卡')
  local cur=F.window(missionID,F.effectiveNow(O,missionID))
  assert(cur and cur.start and cur.finish,'造化开放周期无法解析')
  local nextStart=cur.finish
  local l=assert(O.state.fairyland,'缺少造化仙境记录')
  l.activeStart=l.activeStart or {}
  l.activeStart[tostring(missionID)]=nextStart
  local round=Period.nextRound(O)
  Period.markStep(O,'fairyland-round:'..round..':'..missionID,round)
  O.save()
  return {round=round,missionID=missionID,nextStart=nextStart}
end
-- rule (card_counter COUNTER_HAVOC_TIMES limit minus used). Does NOT clear the current
-- map/node/death list/enemy HP or any box-claim/wins state; the player still starts a real
-- new map via the original RESET flow. This active round never re-claims claimed boxes.
function AC.newHavocRound(O)
  local round=Period.nextRound(O)
  local h=assert(O.state.havocOffline,'缺少大闹天宫记录')
  local p=card_cs_pb
  local limit=require('offline/Havoc').limit()
  h.used=0
  assert(h.used>=0 and h.used<limit or h.used==0,'天宫重置额度恢复无效')
  Period.markStep(O,'havoc-round:'..round,round)
  O.save()
  return {round=round,limit=limit,used=0}
end
return AC
