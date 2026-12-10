-- Separate persisted RNG; original equipment/battle/recruitment streams are untouched.
-- Role card (purple/goldBorder/orange) is one mutually-exclusive roll; peach (9000-year / king)
-- is one mutually-exclusive roll; role and peach are independent; sutra (无字真经) is independent.
-- Probabilities are in basis-points (scale=10000) so 0.25%/0.75%/12.5% are exact.
local X={version=1};local R=require('offline/HavocExtraIndex');local T=require('offline/Tasks')
local E=require('offline/FeatureEconomy');local I=require('offline/CardInstances')
local MOD=2147483647
assert(R.confirmed and R.version==1 and not R.pity and not R.nodeWeight,'天宫奖励配置尚未确认')
local SCALE=R.scale or 10000
function X.next(seed,n)
  assert(E.uint(seed)and seed>0 and seed<MOD and E.uint(n)and n>0 and n<MOD,'天宫奖励随机记录无效')
  local ceiling=math.floor((MOD-1)/n)*n;local steps=0
  repeat seed=seed*48271%MOD;steps=steps+1 until seed-1<ceiling
  return seed,(seed-1)%n+1,steps
end
function X.seed(anchor)
  assert(E.uint(anchor),'天宫奖励时间依据无效');return (anchor%(MOD-1)+464603)%(MOD-1)+1
end
-- returns cards (role/peach card grants), sutra (score item grants), nextSeed, steps
function X.draw(seed,map)
  local d=assert(R.maps[map],'此地图未配置卡牌附加奖励');local cards,sutra={},{}
  local steps=0
  local function random(n)local value,k;seed,value,k=X.next(seed,n);steps=steps+k;return value end
  -- peach: one mutually-exclusive roll (9000-year vs king)
  local p=random(SCALE)
  -- Consume the historical roll while no longer granting card rewards.
  -- role card: one mutually-exclusive roll (purple/goldBorder/orange)
  local q=random(SCALE);local pool,kind
  if q<=d.purpleChanceBp then pool=R.pools.purple;kind='purple'
  elseif q<=d.purpleChanceBp+d.goldBorderChanceBp then pool=R.pools.goldBorder;kind='goldBorder'
  elseif q<=d.purpleChanceBp+d.goldBorderChanceBp+d.orangeChanceBp then pool=R.pools.orange;kind='orange' end
  if pool and #pool>0 then random(#pool) end
  -- sutra: independent roll, at most one per box, into item account
  if d.sutraID~=0 and random(SCALE)<=d.sutraChanceBp then sutra[#sutra+1]={id=d.sutraID,value=1} end
  return cards,sutra,seed,steps
end
function X.preview(map)
  local d=R.maps[map];if not d then return nil end
  return {name=d.name,items={},peachChance=0,purpleChance=0,goldBorderChance=0,
    sutraChance=d.sutraChanceBp/100}
end
-- One operation plans all remaining chests, reserves exactly the actual card count
-- once, then each successful node consumes its immutable plan in original order.
function X.plan(O,map,nodes,b)
  local d=assert(R.maps[map],'天宫地图奖励尚未配置');local h=assert(O.state.havocOffline)
  local multiplier=require('offline/HavocRules').rewardMultiplier
  local ledger=O.state.havocCardRewards
  if not ledger then ledger={version=X.version,policy=R.revision,seed=X.seed(h.equipmentSeedAnchor or h.started),draws=0,receipts={}};O.state.havocCardRewards=ledger end
  assert(ledger.version==X.version and E.uint(ledger.draws)and type(ledger.receipts)=='table','天宫卡牌奖励记录无效')
  local batch={map=map,round=h.round,serial=b.serial,plans={},added={},cursor=1};local seed=ledger.seed;local count=0;local seen={}
  for _,node in ipairs(nodes)do
    assert(E.uint(node)and node>=2 and node%2==0 and node<=d.boxes*2 and not seen[node],'天宫宝箱编号无效');seen[node]=true
    local key=h.round..':'..map..':'..node
    assert(not h.claims[map..':'..node]and not ledger.receipts[key],'此宝箱奖励已领取')
    local cards,sutra,nextSeed,steps=X.draw(seed,map)
    batch.plans[#batch.plans+1]={node=node,key=key,cards=cards,sutra=sutra,seedBefore=seed,seedAfter=nextSeed,steps=steps}
    count=count+#cards*multiplier;seed=nextSeed
  end
  batch.nextID=count>0 and I.reserve(O.state,count)or nil;batch.count=count
  return batch
end
function X.grant(O,map,node,b,batch)
  batch=batch or X.plan(O,map,{node},b)
  local h=O.state.havocOffline;local l=O.state.havocCardRewards;local plan=batch.plans[batch.cursor]
  assert(batch.round==h.round and batch.map==map and batch.serial==b.serial and plan and plan.node==node
    and h.wins[map..':'..(node-1)]and not h.claims[map..':'..node]and not l.receipts[plan.key]
    and l.seed==plan.seedBefore,'天宫卡牌奖励计划已过期')
  local awards,record={},{}
  local multiplier=require('offline/HavocRules').rewardMultiplier
  for _,row in ipairs(plan.cards)do
    for _=1,multiplier do
      local c=O.card(require('offline/PurpleDrops').card(row.resID),1,batch.nextID);batch.nextID=batch.nextID+1
      O.state.cards[#O.state.cards+1]=c;batch.added[#batch.added+1]=c
      awards[#awards+1]={type=card_cs_pb.AWARD_CARD,id=c.resID,value=1}
      record[#record+1]={resID=c.resID,instID=c.instID,kind=row.kind}
    end
  end
  -- sutra enters the real item/score account via E.score (no card instance)
  for _,row in ipairs(plan.sutra or {})do
    local value=row.value*multiplier
    E.score(O.state,row.id,value)
    awards[#awards+1]={type=card_cs_pb.AWARD_SCORE,id=row.id,value=value}
    record[#record+1]={resID=row.id,value=value,kind='sutra'}
  end
  l.receipts[plan.key]={round=h.round,map=map,node=node,serial=b.serial,cards=record,policy=R.revision,seedBefore=plan.seedBefore,seedAfter=plan.seedAfter,steps=plan.steps}
  l.seed=plan.seedAfter;l.draws=l.draws+plan.steps;l.policy=R.revision;batch.cursor=batch.cursor+1
  return awards,batch
end
return X
