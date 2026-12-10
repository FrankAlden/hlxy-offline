-- Local settlement for the two original treasure-hunt screens.
local H={}
local P=card_cs_pb
local Tasks=require('offline/Tasks')
local function state(O)
  local s=O.state.treasureHunts
  if not s then s={day=Tasks.day(Tasks.now(O)),dig=0,xunbao=0,points=0,
    freeDig=1,freeXunbao=1};O.state.treasureHunts=s end
  if s.digTotal==nil then s.digTotal=s.dig end
  if not s.digClaims then s.digClaims={}end
  local day=Tasks.day(Tasks.now(O))
  if day>s.day then s.day=day;s.dig=0;s.xunbao=0;s.freeDig=1;s.freeXunbao=1 end
  return s
end
local function counter(id,free)
  -- Protocol val is the number USED; the client computes max-val.
  return {ID=id,val=1-free,max=1}
end
function H.info(O)
  return state(O)
end
function H.syncUI(O,xunbao)
  local s=state(O)
  RevealerLogic.freeRevealerMaxTimes=1
  RevealerLogic.updateLeftFreeTimes(xunbao and s.freeXunbao or s.freeDig)
  RevealerLogic.updateTotalTimes(xunbao and require('offline/TreasureSeason').points(O)or s.digTotal)
end
function H.login(O,counters)
  local s=state(O)
  counters.item[#counters.item+1]=counter(P.COUNTER_FREE_DIG,s.freeDig)
  counters.item[#counters.item+1]=counter(P.COUNTER_FREE_XUNBAO,s.freeXunbao)
  return require('offline/TreasureSeason').points(O)
end
local function amount(id)
  local prefix=math.floor(id/1000000)
  if prefix==1 then return 'tb',id%1000000 end
  if prefix==2 then return 'by',(id%1000000)*10000 end
  if prefix==4 then return 'xp',(id%1000000)*10000 end
end
local function kind(id,xunbao)
  local currency,value=amount(id)
  if currency=='xp' and xunbao then return 'xp',value,6 end
  if currency then return currency,value,xunbao and
    (currency=='tb' and P.ENM_XUNBAO_ITEM_TB or P.ENM_XUNBAO_ITEM_BY) or
    (currency=='tb' and P.ENM_RES_CARDDICE_TYPE_TB or P.ENM_RES_CARDDICE_TYPE_BY) end
  if id==3056000 then return 'points',6000,xunbao and P.ENM_XUNBAO_ITEM_POINTS or P.ENM_RES_CARDDICE_TYPE_POINTS end
  if card_hero_desc[id]then return 'card',1,xunbao and P.ENM_XUNBAO_ITEM_CARD or P.ENM_RES_CARDDICE_TYPE_CARD end
  require('restable/card_scoredesc')
  if card_scoredesc[id]then return 'score',1,xunbao and P.ENM_XUNBAO_ITEM_SCORE or P.ENM_RES_CARDDICE_TYPE_SCORE end
end
local digPool,xunbaoPool,xunbaoPurple,xunbaoOther,xunbaoPurpleDenominator,xunbaoOriginalPurple
local function pools()
  if digPool then return end
  require('restable/card_market_dig')
  require('restable/card_market_xunbao_desc')
  digPool={};xunbaoPool={}
  -- Register missing main-character gold-border cards in the original Yaoguang
  -- treasure table so both the draw and the original gallery use the same rows.
  for id,h in pairs(card_hero_desc)do
    if math.floor(id/1000000)==21 and h.Type==1 and h.Star==5 and h.StrenLevel==0
      and h.HasGoldenBox==1 and h.InitHP>1 and h.InitAtk>1 and h.AvatarID~=0 and h.MaxLevel>1
      and not card_market_dig[id] then
      card_market_dig[id]={ID=id,Radio=1,Star=5,Num=1,Name=h.Name}
    end
  end
  for id,d in pairs(card_market_dig)do
    if d.Radio>0 and kind(id,false)then digPool[#digPool+1]={id=id,weight=d.Radio}end
  end
  table.sort(digPool,function(a,b)return a.id<b.id end)
  for _,d in pairs(card_market_xunbao_desc)do
    if kind(d.ItemID,true)then
      local currency=amount(d.ItemID)
      local count=currency and 1 or tonumber(d.ItemInfo:match('%*(%d+)$'))or 1
      xunbaoPool[#xunbaoPool+1]={id=d.ItemID,count=count}
    end
  end
  table.sort(xunbaoPool,function(a,b)return a.id<b.id end)
  xunbaoPurple={};xunbaoOther={};xunbaoOriginalPurple=0
  local priorEntries=0
  for _,item in ipairs(xunbaoPool)do
    if amount(item.id)~='xp' and item.id~=63000002 then priorEntries=priorEntries+1 end
    local h=card_hero_desc[item.id]
    if h and h.Type==1 and h.Star==5 then xunbaoOriginalPurple=xunbaoOriginalPurple+1 end
    if not h or (h.Type~=1 and h.Type~=2) then xunbaoOther[#xunbaoOther+1]=item end
  end
  for id,h in pairs(card_hero_desc)do
    local family=math.floor(id/1000000)
    if (family==21 or family==22) and h.Type==1 and h.Star==5 and h.StrenLevel==0
      and h.HasGoldenBox==1 and h.InitHP>1 and h.InitAtk>1 and h.AvatarID~=0 and h.MaxLevel>1 then
      xunbaoPurple[#xunbaoPurple+1]={id=id,count=1}
    end
  end
  table.sort(xunbaoPurple,function(a,b)return a.id<b.id end)
  xunbaoPurpleDenominator=3*priorEntries
  assert(#digPool>0 and #xunbaoPool>0,'寻宝奖池没有可结算的奖励')
end
function H.xunbaoOdds()
  pools();return xunbaoOriginalPurple,xunbaoPurpleDenominator
end
function H.xunbaoCards()
  pools();local out={};for i,v in ipairs(xunbaoPurple)do out[i]=v.id end;return out
end
function H.pickXunbao(O)
  pools()
  if #xunbaoPurple==0 then return xunbaoOther[O.rand(#xunbaoOther)]end
  assert(#xunbaoOther>0,'秘境寻宝缺少非紫卡奖池')
  -- Current purple chance is two thirds of v141 (one third of the original).
  local group=O.rand(xunbaoPurpleDenominator)<=xunbaoOriginalPurple and xunbaoPurple or xunbaoOther
  return group[O.rand(#group)]
end
local function choose(O,pool,weighted)
  if not weighted then return pool[O.rand(#pool)]end
  local total=0;for _,v in ipairs(pool)do total=total+v.weight end
  local roll=O.rand(total)
  for _,v in ipairs(pool)do roll=roll-v.weight;if roll<=0 then return v end end
  error('寻宝奖池权重无效')
end
function H.multiplier(id)
 if card_hero_desc[id]or id==P.FRACTION_CONVERT_ID or id==3056000 then return 1 end
 return 10
end
function H.preview(row)
 if not row then return nil end
 local out=Tasks.clone(row);out.Num=(row.Num or 1)*H.multiplier(row.ResID);return out
end
local function grant(O,id,count,xunbao,notices)
  if card_hero_desc[id]then id=require('offline/PurpleDrops').card(id)end
  local ty,value,wire=kind(id,xunbao)
  assert(ty,'寻宝奖励配置无法结算')
  count=count*H.multiplier(id) -- Cards/tickets and activity counters retain their original quantities.
  local r=O.state.role
  if ty=='card'then
    for _=1,count do
      local c=O.card(id,1,require('offline/CardInstances').allocate(O.state))
      O.state.cards[#O.state.cards+1]=c
      notices[#notices+1]=O.response(P.INSERT,'cardInsert',{card=c})
    end
  elseif ty=='score'then
    local key=tostring(id);require('offline/FeatureEconomy').score(O.state,id,count)
    notices[#notices+1]=O.response(P.SCORE_CHG,'cardChg',
      {scoreID=id,scoreValue=O.state.scores[key]})
  elseif ty=='xp'then
    require('offline/RoleProgression').add(r,value*count,O.state)
  elseif ty=='points'then
    require('offline/FeatureEconomy').point(O.state,P.POINTS_PRACTICE,value*count)
    notices[#notices+1]=O.response(P.POINT_CHG,'pointsChg',{pointType=P.POINTS_PRACTICE,
      pointValue=require('offline/FeatureEconomy').points(O.state,P.POINTS_PRACTICE)})
  else
    require('offline/FeatureEconomy').money(O.state,ty,value*count)
  end
  return {ID=id,Type=wire,Num=count}
end
function H.draw(O,cmd)
  local xunbao=cmd==P.CARD_MARKET_XUNBAO_1 or cmd==P.CARD_MARKET_XUNBAO_10
  local ten=cmd==P.CARD_MARKET_XUNBAO_10 or cmd==P.CARD_MARKET_DIG_10
  assert(xunbao or cmd==P.CARD_MARKET_DIG_1 or cmd==P.CARD_MARKET_DIG_10,'寻宝指令无效')
  pools()
  local s=state(O);local freeKey=xunbao and 'freeXunbao' or 'freeDig'
  local free=not ten and s[freeKey]>0
  local cost=free and 0 or(xunbao and(ten and P.PRICE_XUNBAO_TB_10 or P.PRICE_XUNBAO_TB_1)
    or(ten and P.PRICE_DIG_10 or P.PRICE_DIG_1))
  assert(O.state.role.tb>=cost,'寻宝钻石不足')
  if not xunbao then
    require('restable/card_vip_desc')
    local limit=card_vip_desc[O.state.role.vipLevel].DigNum
    assert(s.dig+(ten and 10 or 1)<=limit,'瑶池寻宝今日次数已用完')
  end
  local units,notices={},{}
  for _=1,(ten and 10 or 1)do
    local prize=xunbao and H.pickXunbao(O) or choose(O,digPool,true)
    units[#units+1]=grant(O,prize.id,prize.count or 1,xunbao,notices)
  end
  O.state.role.tb=O.state.role.tb-cost
  if free then s[freeKey]=s[freeKey]-1 end
  if xunbao then s.xunbao=s.xunbao+(ten and 10 or 1);s.points=s.points+(ten and 10 or 1)
  else
    s.dig=s.dig+(ten and 10 or 1);s.digTotal=s.digTotal+(ten and 10 or 1)
    require('restable/card_market_dig_nodedesc')
    local ids={};for id in pairs(card_market_dig_nodedesc)do ids[#ids+1]=id end;table.sort(ids)
    for _,id in ipairs(ids)do if s.digTotal>=id and not s.digClaims[tostring(id)]then
      local reward=card_market_dig_nodedesc[id]
      grant(O,reward.ResID,reward.Num,false,notices)
      s.digClaims[tostring(id)]=true
    end end
  end
  for _,message in ipairs(notices)do O.emit(message)end
  O.emit(O.response(P.MARKET,'market',{cmd=cmd,
    cardDices={Unit=units,remainTimes=s[freeKey],digNum=xunbao and require('offline/TreasureSeason').points(O)or s.digTotal}}))
  O.emit(O.response(P.MISC,'cardMisc',{cmd=P.UPDATE_COUNTER,
    counters={item={counter(xunbao and P.COUNTER_FREE_XUNBAO or P.COUNTER_FREE_DIG,s[freeKey])}}}))
  O.property()
  O.save(xunbao and {kind='xunbao',count=ten and 10 or 1} or nil)
end
function H.rank(O)
  local s=state(O)
  O.emit(O.response(P.MARKET,'market',{cmd=P.CARD_MARKET_XUNBAO_GET_RANKLIST,
    xunBaoRankList=require('offline/TreasureRanking').build(O,require('offline/TreasureSeason').points(O))}))
end
return H
