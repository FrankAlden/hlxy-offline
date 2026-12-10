-- Original SWEEP (52), original reward messages and UI. No network/payment SDK.
-- See output/v20-notes.md for source-backed gates and the offline supplements.
local S={version=1,maxBatch=10}
local peachMissions = {[41301101]=true,[41301102]=true,[41301103]=true}
function S.isPeachMission(id)
  return peachMissions[id] == true
end
local Missions=require('offline/MissionCatalog')
local partnerChapters={[31]=true,[32]=true,[33]=true,[34]=true}
function S.isPartnerMission(id)
  local world, chapter=Missions.parts(id)
  return world==3 and partnerChapters[chapter]==true
end
local Rewards=require('offline/CompletionRewards')
local Drops=require('offline/BattleDrops')
local Tasks=require('offline/Tasks')
local clone=Tasks.clone
local bindings=setmetatable({},{__mode='k'})
local replies=setmetatable({},{__mode='k'})
local issued=0
local delivered=0

function S.now(O)return O.testSweepTime or Tasks.now(O)end
function S.refresh(O)
  local day=Tasks.day(S.now(O));local ledger=O.state.sweeps;local changed=false
  if not ledger then
    ledger={version=S.version,lastSerial=0,daily={day=day,freeUsed=0,missions={}}}
    O.state.sweeps=ledger;changed=true
  end
  assert(ledger.version==S.version and type(ledger.daily)=='table'
    and type(ledger.lastSerial)=='number' and type(ledger.daily.missions)=='table',
    '扫荡存档无效')
  -- Clock rollback cannot reset a day's rewards again.
  if day>ledger.daily.day then
    ledger.daily={day=day,freeUsed=0,missions={}};changed=true
  end
  return changed
end
function S.free(O)
  S.refresh(O)
  return math.max(0,card_vip_desc[O.state.role.vipLevel].FreeSweepTimes-O.state.sweeps.daily.freeUsed)
end
function S.remaining(O,id)
  if require('offline/Fairyland').isMission(id)then return require('offline/Fairyland').remaining(O,id)end
  S.refresh(O)
  -- v66：困难副本/蟠桃园的有效每日上限由集中政策给出（普通副本原值 -1 保持不变）。
  local desc=assert(card_pworld_desc[id],'关卡不存在')
  local limit=require('offline/UnlimitedRules').missionLimit(id)
  if limit==nil then limit=desc.PlayLimit end
  if limit<0 then return -1 end
  return math.max(0,limit-(O.state.sweeps.daily.missions[tostring(id)] or 0))
end
function S.recordClear(O,id)
  if require('offline/Fairyland').isMission(id)then return require('offline/Fairyland').recordClear(O,id)end
  S.refresh(O)
  local d=O.state.sweeps.daily.missions;local key=tostring(id)
  d[key]=(d[key] or 0)+1
end
function S.onLogin(O)
  if S.refresh(O)then O.save()end
  -- Login has already restored all committed resources. Older receipts must
  -- never reinsert a subsequently consumed/stored card or add a scroll again.
  delivered=O.state.sweeps.lastSerial
  return S.free(O)
end

local function fingerprint(q)return q.missionID..':'..q.sweepTimes..':'..q.reason end
function S.attach(O,req,serial)
  if not O.state or not O.state.sweeps then O.init()end
  local old=bindings[req]
  if old then return old.serial end
  if not serial then
    issued=math.max(issued,O.state.sweeps.lastSerial)+1;serial=issued
  end
  assert(type(serial)=='number' and serial>=1 and serial%1==0 and serial<4294967296,
    '扫荡操作编号无效')
  -- C2SSweep has no operation-ID field. Keep a local envelope on the original
  -- protobuf object; retries reuse it. The committed serial/receipt is durable.
  bindings[req]={serial=serial,key=fingerprint(req.msg2s.sweep)}
  return serial
end
function S.acceptResponse(msg)
  if msg.eno~=0 then return true end
  local serial=replies[msg]
  if not serial or serial<=delivered then return false end
  delivered=serial;return true
end

local function response(O,data,serial)
  local msg=O.response(card_cs_pb.SWEEP,'sweep',data)
  replies[msg]=serial
  return msg
end
local function reject(condition,code,why)
  if not condition then error('SWEEP_ERROR:'..code..':'..why,0)end
end

function S.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.sweep;local bound=bindings[req]
  assert(bound,'扫荡操作缺少编号，请从扫荡界面重新操作')
  assert(bound.key==fingerprint(q),'扫荡操作内容已改变')
  local ledger=O.state.sweeps;local serial=bound.serial
  if serial==ledger.lastSerial then
    assert(ledger.receipt and ledger.receipt.key==bound.key,'重复扫荡编号内容不一致')
    local data=clone(ledger.receipt.data);data.leftFreeTimes=S.free(O)
    O.emit(response(O,data,serial));return
  end
  assert(serial>ledger.lastSerial,'扫荡操作已过期，请重新点击按钮')
  local mission=card_pworld_desc[q.missionID];local world=Missions.parts(q.missionID)
  local partner=S.isPartnerMission(q.missionID)
  reject(mission and (world==1 or world==2 or S.isPeachMission(q.missionID) or partner),
    p.SWEEP_MISSION_ERR,'该副本不支持扫荡')
  reject(q.reason==1 or(q.reason==2 and world==2 and #require('offline/HardPurple').pool(q.missionID)>0),p.SWEEP_MISSION_ERR,'扫荡类型与关卡不符')
  local count=q.sweepTimes;local r=O.state.role
  reject(count%1==0 and count>=1 and count<=S.maxBatch,p.SWEEP_FAIL,'扫荡次数须为 1 到 10')
  reject(r.level>=(mission.OpenLevel or 0) and (mission.FeatureID or 0)==0,
    p.SWEEP_NOT_OPEN,'关卡等级或开放条件未满足')
  if not partner then
    local finished=0
    for id,stars in pairs(O.state.cleared)do
      local n=tonumber(id)
      if stars>0 and Missions.parts(n)==1 then finished=math.max(finished,n)end
    end
    reject(finished>=41100201,p.SWEEP_NOT_OPEN,'普通副本需先通关 2-1')
  end
  local star=O.state.cleared[tostring(q.missionID)] or 0
  reject(star>0,p.SWEEP_NOT_PASS,'关卡尚未通关')
  reject(star==3,p.SWEEP_NOT_ALLSTAR,'关卡需三星通关')
  local vip=assert(card_vip_desc[r.vipLevel])
  reject(vip.SweepLimit>=count,p.SWEEP_NO_POWER,'当前 VIP 不支持此次扫荡次数')
  local remaining=S.remaining(O,q.missionID)
  reject(remaining<0 or remaining>=count,p.SWEEP_NO_MISSIONTIMES,'关卡今日剩余次数不足')
  local ap=require('offline/Stamina').cost(q.missionID)*count
  reject(r.ap>=ap,p.SWEEP_NO_AP,'体力不足')
  -- Validate the complete guaranteed loot before any debit. Missing server-only
  -- monster/card mappings fail explicitly; never silently skip an enemy.
  local waves={}
  for stage,wave in ipairs(mission.Rounds)do
    local ids={}
    for _,id in ipairs(wave.Monsters)do if id~=0 then ids[#ids+1]=Drops.cardID(id,q.missionID)end end
    if #ids>0 then waves[#waves+1]={stage=stage,ids=ids}end
  end
  reject(#waves>0,p.SWEEP_MISSION_ERR,'关卡缺少可用波次')
  local cardCount=0;for _,wave in ipairs(waves)do cardCount=cardCount+#wave.ids end
  local nextID=require('offline/CardInstances').reserve(O.state,(cardCount+1)*count)
  require('offline/Stamina').consume(O,ap)
  local data={leftFreeTimes=S.free(O),costTb=0,frdPoint=0,reason=q.reason,result={}}
  local changes={}
  for n=1,count do
    local a={cards={list={}},jifen={jifenIDs={}},points={points={}},exp=0,by=0,tb=0}
    for _,wave in ipairs(waves)do
      local xp,by=Rewards.wave(O,wave.stage,q.missionID);a.exp=a.exp+xp;a.by=a.by+by
      for _,id in ipairs(wave.ids)do
        if O.rand(100)<=10 then a.cards.list[#a.cards.list+1]=Rewards.card(O,id,nextID);nextID=nextID+1 end
      end
    end
    local forced=require('offline/HardPurple').finish(O,q.missionID,a.cards.list)
    if forced then a.cards.list[#a.cards.list+1]=Rewards.card(O,forced,nextID);nextID=nextID+1 end
    a.tb=Rewards.finish(O,q.missionID,3)
    local materials,updates=Rewards.materials(O,q.missionID)
    for i,material in ipairs(materials)do a.jifen.jifenIDs[#a.jifen.jifenIDs+1]=material;changes[updates[i].scoreID]=updates[i]end
    S.recordClear(O,q.missionID)
    -- Tasks/collections refresh per actual clear; disk commit is deferred by
    -- Tasks.install until every response is successfully constructed.
    O.save({kind='battle',missionID=q.missionID,cleared=true,cards=a.cards.list,collectionDelta=true})
    data.result[#data.result+1]=a
  end
  ledger.lastSerial=serial;ledger.receipt={key=bound.key,data=clone(data)}
  local ack=response(O,data,serial)
  local out=O.propertyMessages(r)
  out[#out+1]=ack -- Original LootLogic adds full CardInsts and score deltas once.
  for _,change in pairs(changes)do out[#out+1]=O.response(p.SCORE_CHG,'cardChg',change)end
  out[#out+1]=O.response(p.MISSION_INFO,'missionInfo',{missions={S.missionInfo(O,q.missionID)}})
  O.save({collectionDelta=true,cards={}})
  for _,msg in ipairs(out)do O.emit(msg)end
end

function S.missionInfo(O,id)
  if require('offline/Fairyland').isMission(id)then return require('offline/Fairyland').missionInfo(O,id)end
  local xp=0
  for stage,wave in ipairs(card_pworld_desc[id].Rounds)do
    for _,monster in ipairs(wave.Monsters)do if monster~=0 then xp=xp+Rewards.experience(id,stage);break end end
  end
  return {missionID=id,fightableNum=S.remaining(O,id),starNum=require('offline/MissionCatalog').stars(O.state,id),
    costAp=require('offline/Stamina').cost(id),costApMul=1000,lootBy=0,lootByMul=0,difficultyMul=0,awardXp=xp,awardXpMul=1000}
end
function S.clientMission(info)
  local out=clone(info)
  out.costAp=card_pworld_desc[info.missionId].ApCost;out.costApMul=1000
  return out
end
function S.clientFree(O)
  require('offline/ViewRefresh').run(O,{'sweeps'},S.refresh)
  return S.free(O)
end
function S.ensureRewardSlots(ui,count)
  -- Online prefab has a finite grid. Guaranteed enemy drops need as many
  -- actual icons as the result contains, using that prefab's own spacing.
  local first,second,nextRow=ui.awardsprite1,ui.awardsprite2,ui.awardsprite6
  if not first or not second or not nextRow then return end
  local x,y=first:getPositionX(),first:getPositionY()
  local dx=second:getPositionX()-x;local dy=nextRow:getPositionY()-y
  for i=1,count do
    local key='awardsprite'..i
    if not ui[key]then
      local sprite=CCSprite:create()
      sprite:setContentSize(first:getContentSize())
      sprite:setAnchorPoint(first:getAnchorPoint())
      sprite:setPosition(x+((i-1)%5)*dx,y+math.floor((i-1)/5)*dy)
      first:getParent():addChild(sprite);ui[key]=sprite
    end
  end
end
return S
