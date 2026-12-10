-- Correct chapter summaries and transactional original MISC/MISSION_AWARD.
-- v26 resolves original typed resources; old receipts stay intact, no substitute.
local S={version=1}
local C=require('offline/MissionCatalog')
local Policy=require('offline/StarRewardPolicy')
require('restable/card_mission_award_desc');require('restable/card_loot_base_desc')
local seen=setmetatable({},{__mode='k'})
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
function S.refresh(O)
  local l=O.state.missionAwards
  if not l then
    local unknown={}
    for root in pairs(C.get().groups)do if C.summary(O.state,root)>0 then unknown[tostring(root)]=true end end
    O.state.missionAwards={version=S.version,claims={},legacyUnknown=unknown,migratedAt=require('offline/Tasks').now(O)}
    return true
  end
  assert(l.version==S.version and type(l.claims)=='table'and type(l.legacyUnknown)=='table','章节领奖存档无效')
  for id,mask in pairs(l.claims)do
    local d=card_mission_award_desc[tonumber(id)]
    assert(d and uint(mask)and mask<2^#d.AwardList,'章节领奖位图无效')
  end
  if l.offlineV25 then
    assert(l.offlineV25.policy==Policy.legacyID and type(l.offlineV25.claims)=='table','离线星级奖励领取记录无效')
    for id,mask in pairs(l.offlineV25.claims)do local d=card_mission_award_desc[tonumber(id)]
      assert(d and uint(mask)and mask<2^#d.AwardList,'离线星级奖励位图无效')
    end
  end
  if l.offlineV26 then
    assert(l.offlineV26.policy==Policy.id and type(l.offlineV26.claims)=='table'
      and type(l.offlineV26.receipts)=='table','修正星级奖励领取记录无效')
    for id,mask in pairs(l.offlineV26.claims)do local d=card_mission_award_desc[tonumber(id)]
      assert(d and uint(mask)and mask<2^#d.AwardList,'修正星级奖励位图无效')
    end
  end
  for id,value in pairs(l.points or {})do assert(PointsType[tonumber(id)]and uint(value),'积分奖励账户无效')end
  -- v73: receipts 明细已停止写入；旧档里残留的明细在这里一次性清空（空表保留以通过上面的
  -- 类型断言）。清空后 next() 为 nil，后续登录不再重复触发保存。
  if l.offlineV26 and next(l.offlineV26.receipts)then l.offlineV26.receipts={};return true end
  return false
end
function S.mask(state,id)
  local ledger=state.missionAwards;if not ledger then return 0 end
  local mask=0
  for _,claims in ipairs({ledger.claims,ledger.offlineV25 and ledger.offlineV25.claims or {},
    ledger.offlineV26 and ledger.offlineV26.claims or {}})do
    local a=claims[tostring(id)]or 0;local bit=1
    while a>0 do
      if a%2==1 and math.floor(mask/bit)%2==0 then mask=mask+bit end
      a=math.floor(a/2);bit=bit*2
    end
  end
  return mask
end
function S.onLogin(O)
  S.delivered={}
  for id in pairs(card_mission_award_desc)do S.delivered[id..':'..S.mask(O.state,id)]=true end
end
function S.claimed(state,id,idx)return math.floor(S.mask(state,id)/2^idx)%2==1 end
function S.progress(state)
  local out={normalFinishedMissionID=C.finished(state,1),eliteFinishedMissionID=C.finished(state,2),
    normalMissionGate={info={}},eliteMissionGate={info={}},actFinishList={}}
  for root,d in pairs(card_mission_award_desc)do
    local g=C.get().groups[root]
    if g then
      local total,least=C.summary(state,root)
      local list=g.type==1 and out.normalMissionGate.info or out.eliteMissionGate.info
      list[#list+1]={missionID=root,star=least,totalStar=total,award=S.mask(state,root)}
    end
  end
  for id in pairs(state.cleared)do local n=tonumber(id)
    if n and card_pworld_desc[n]and C.parts(n)==3 and C.stars(state,n)>0 then out.actFinishList[#out.actFinishList+1]=n end
  end
  return out
end
local function scalar(v)
  if v==''or v==nil then return 0 end
  v=tonumber(v);assert(uint(v),'星级奖励含无法确认的数值表达式');return v
end
function S.reward(lootID)
  local d=assert(card_loot_base_desc[lootID],'星级奖励缺少原始掉落表 LootID='..tostring(lootID)..'，未发奖且未占用领取资格')
  assert(d.ID==lootID and d.ExecChance==10000 and d.Type==2 and d.AwardNum==0
    and d.SendType==0 and (d.MailID or 0)==0,'星级奖励随机或邮件规则尚未确认')
  assert(scalar(d.Vip)==0,'星级奖励充值字段规则未确认')
  local out={by=scalar(d.By),tb=scalar(d.Tb),ap=scalar(d.Ap),xp=scalar(d.Xp),items={}}
  for _,a in ipairs(d.Awards)do if a.AwardID~=0 then
    assert(a.Chance==0 and uint(a.Num)and a.Num>0,'星级奖励掉落概率或数量未确认')
    local h=card_hero_desc[a.AwardID]
    if h then
      assert(uint(d.CardLevel)and d.CardLevel>=1 and d.CardLevel<=h.MaxLevel,'奖励卡等级未确认')
      out.items[#out.items+1]={kind='card',id=a.AwardID,n=a.Num,level=d.CardLevel}
    else
      require('restable/card_scoredesc');assert(card_scoredesc[a.AwardID],'星级奖励物品类型未支持')
      out.items[#out.items+1]={kind='score',id=a.AwardID,n=a.Num}
    end
  end end
  assert(out.by+out.tb+out.ap+out.xp>0 or #out.items>0,'原奖励为空')
  return out
end
function S.resolve(id,idx)
  local d=card_mission_award_desc[id];local a=d and d.AwardList[idx+1]
  assert(a and a.Cond>0,'奖励档位不存在')
  local ok,reward=pcall(S.reward,a.LootID)
  if ok then reward.source='original';reward.icon=a.IconID;reward.display=a.Display;return reward end
  return Policy.fallback(a)
end
function S.available(state,id,idx)
  local ok,why=pcall(S.resolve,id,idx);return ok,ok and nil or why
end
function S.presentation(id,index)
  local ok,reward=pcall(S.resolve,id,index-1)
  if ok then return reward.icon,reward.display end
  local d=card_mission_award_desc[id];local a=d and d.AwardList[index]
  return a and a.IconID or 0,a and not Policy.amount(a.Display)and '数量待确认'or '奖励待确认'
end
function S.pointsLogin(state)
  local out={points={}}
  for id,value in pairs(state.missionAwards and state.missionAwards.points or {})do
    out.points[#out.points+1]={type=tonumber(id),value=value}
  end
  table.sort(out.points,function(a,b)return a.type<b.type end);return out
end
-- Read-only report: no compensation, eligibility change, or automatic grant.
function S.correctionCandidates(state)
  local l=state.missionAwards;local old=l and l.offlineV25;local out={}
  if not old or old.policy~=Policy.legacyID then return out end
  for id,mask in pairs(old.claims)do local root=tonumber(id);local d=card_mission_award_desc[root]
    if d then for index,a in ipairs(d.AwardList)do
      local bit=2^(index-1);local reliable=math.floor((l.claims[id]or 0)/bit)%2==1
      local oldCurrency=(a.IconID==10000001 or a.IconID==10000002)and Policy.amount(a.Display)
      if math.floor(mask/bit)%2==1 and not reliable and not oldCurrency and not card_loot_base_desc[a.LootID]then
        local ok,reward=pcall(S.resolve,root,index-1)
        out[#out+1]={missionID=root,awardIdx=index-1,confirmed=ok,reward=ok and reward or nil,
          reason=not ok and tostring(reward)or nil,evidence=Policy.legacyID..'/chapter-tier-bitmap'}
      end
    end end
  end
  table.sort(out,function(a,b)return a.missionID==b.missionID and a.awardIdx<b.awardIdx or a.missionID<b.missionID end)
  return out
end
local resources=setmetatable({},{__mode='k'})
local consumers=setmetatable({},{__mode='k'})
function S.acceptResource(msg,consumer)
  local r=resources[msg];if not r then return true end
  local used=consumers[msg]or {};if used[consumer]then return false end
  local state=Offline.state
  if r.kind=='score'and (state.scores[tostring(r.id)]or 0)~=r.value then return false end
  if r.kind=='points'and (state.missionAwards.points[tostring(r.id)]or 0)~=r.value then return false end
  if r.kind=='property'and (state.role.by~=r.by or state.role.tb~=r.tb or state.role.accuTb~=r.accuTb)then return false end
  used[consumer]=true;consumers[msg]=used;return true
end
local insertMessages=setmetatable({},{__mode='k'})
local inserted=setmetatable({},{__mode='k'})
function S.acceptInsert(msg)
  local id=insertMessages[msg]
  if not id then return true end -- Keep unrelated card grant consumers unchanged.
  if inserted[msg]or not Offline.find(id)then return false end
  inserted[msg]=true;return true
end
function S.claim(O,q)
  local id,idx=q.missionID,q.awardIdx;local d=assert(card_mission_award_desc[id],'星级奖励入口不存在')
  assert(uint(idx)and idx<#d.AwardList,'星级奖励档位无效')
  local a=d.AwardList[idx+1];assert(a.Cond>0 and a.LootID>0,'奖励档位未配置')
  local function reply()return O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.MISSION_AWARD,
    missionAward={missionID=id,award=S.mask(O.state,id)}})end
  if S.claimed(O.state,id,idx)then O.emit(reply());return end
  local total=C.summary(O.state,id);assert(total>=a.Cond,'章节总星数未达标')
  local entry=assert(card_pworld_desc[id]);assert(O.state.role.level>=entry.OpenLevel and entry.FeatureID==0,'章节尚未开放')
  if C.parts(id)==2 then
    local _,chapter=C.parts(id);local normal
    for _,g in pairs(C.get().groups)do if g.type==1 and g.chapter==chapter then normal=g;break end end
    assert(normal and C.stars(O.state,normal.missions[#normal.missions])>0,'对应普通章节尚未通关')
    assert((C.rank(C.finished(O.state,1))or 0)>=(C.rank(41100310)or math.huge),'精英副本尚未开放')
  end
  local ok,why=S.available(O.state,id,idx);assert(ok,why)
  local reward=S.resolve(id,idx);local r=O.state.role;local out={}
  for _,key in ipairs({'by','tb','ap'})do
    local value=r[key]+reward[key]
    assert(key=='by'and require('offline/GoldBalance').valid(value)or key=='tb'and require('offline/DiamondBalance').valid(value)or key=='ap'and uint(value),'星级奖励资源超出范围');r[key]=value
  end
  require('offline/RoleProgression').add(r,reward.xp,O.state)
  for _,item in ipairs(reward.items)do
    if item.kind=='card'then
      for n=1,item.n do
        local c=O.card(item.id,item.level,require('offline/CardInstances').allocate(O.state))
        O.state.cards[#O.state.cards+1]=c
        local msg=O.response(card_cs_pb.INSERT,'cardInsert',{card=c});insertMessages[msg]=c.instID;out[#out+1]=msg
      end
    elseif item.kind=='score'then
      local key=tostring(item.id);local value=(O.state.scores[key]or 0)+item.n
      assert(uint(value),'奖励道具数量超出协议范围');O.state.scores[key]=value
      local msg=O.response(card_cs_pb.SCORE_CHG,'cardChg',{scoreID=item.id,scoreValue=value})
      resources[msg]={kind='score',id=item.id,value=value};out[#out+1]=msg
    elseif item.kind=='points'then
      local ledger=O.state.missionAwards;ledger.points=ledger.points or {}
      local key=tostring(item.id);local value=(ledger.points[key]or 0)+item.n
      assert(PointsType[item.id]and uint(value),'奖励积分账户或数值无效');ledger.points[key]=value
      local msg=O.response(card_cs_pb.POINT_CHG,'pointsChg',{pointType=item.id,pointValue=value})
      resources[msg]={kind='points',id=item.id,value=value};out[#out+1]=msg
    else error('星级奖励资源分支无效')
    end
  end
  -- Never rewrite unknown history as unclaimed, or alter reliable original
  -- claim bits. This separately records the newly authorized offline grant.
  local ledger=O.state.missionAwards
  ledger.offlineV26=ledger.offlineV26 or {policy=Policy.id,claims={},receipts={}}
  ledger.offlineV26.claims[tostring(id)]=(ledger.offlineV26.claims[tostring(id)]or 0)+2^idx
  -- v73: 不再写 receipts 明细。防重复领取只依赖上面的 claims 位图（S.mask/S.claimed 都只读
  -- 位图），全树没有任何地方读取 receipts 的内容；保留空表是为了通过加载时的类型断言。
  for _,m in ipairs(O.propertyMessages(r))do
    if m.msg2c.type==card_cs_pb.PROPERTY then resources[m]={kind='property',by=r.by,tb=r.tb,accuTb=r.accuTb}end
    out[#out+1]=m
  end
  out[#out+1]=reply();O.save()
  for _,m in ipairs(out)do O.emit(m)end
end
function S.clientSync()
  if not MissionLogic or not Offline or not Offline.state then return end
  for id,info in pairs(MissionLogic.MissionList or {})do info.starNum=C.stars(Offline.state,id)end
  for _,g in ipairs(MissionLogic.PWorldFinishAwardList or {})do
    local id=g.pAwardDesc.ID
    if C.get().groups[id]then
      g.TotalStar,g.Star=C.summary(Offline.state,id)
      g.Award=TheCommon.ConvertInt32ToBit_Little(S.mask(Offline.state,id))
    end
  end
end
function S.clientReply(msg)
  if msg.msg2c.cardMisc.cmd~=card_cs_pb.MISSION_AWARD then return false end
  if msg.eno~=0 then return true end
  local q=msg.msg2c.cardMisc.missionAward;local key=q.missionID..':'..q.award
  S.delivered=S.delivered or {}
  if seen[msg]or S.delivered[key]or q.award~=S.mask(Offline.state,q.missionID)then return true end
  seen[msg]=true;S.delivered[key]=true;S.clientSync();return false
end
return S
