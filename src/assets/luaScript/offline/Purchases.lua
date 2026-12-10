-- In-process, free diamond purchases. No SDK, account, receipt or network call.
local P={version=1}
local catalog=require('offline/PurchaseCatalog')
require('restable/card_vip_desc')

local function clone(t)
  if type(t)~='table' then return t end
  local out={};for k,v in pairs(t)do out[k]=clone(v)end;return out
end

function P.has(mask,index)return math.floor((mask or 0)/2^(index-1))%2==1 end
function P.product(id)
  for _,item in pairs(catalog)do if item.payIndex==id then return item end end
end

function P.level(total)
  assert(type(total)=='number' and total>=0 and total==math.floor(total),'累计购买数值无效')
  local level=0
  for id,desc in pairs(card_vip_desc)do
    if total>=desc.Tb and id>level then level=id end
  end
  return level
end

local function updateVip(role)
  local before=assert(card_vip_desc[role.vipLevel or 0],'VIP 等级配置不存在')
  role.vipLevel=P.level(role.accuTb)
  local after=card_vip_desc[role.vipLevel]
  -- Add only the difference; retain the save's existing base/expanded capacity.
  for key,field in pairs({leaderShip='ExLeadership',bagLimit='ExBag',
      storageLimit='ExStorage',frdLimit='ExFriends'})do
    role[key]=role[key]+after[field]-before[field]
  end
end

function P.migrate(state)
  if state.purchases then
    assert(state.purchases.version==P.version,'免费购买存档版本不支持')
    return false
  end
  state.purchases={version=P.version,lastSerial=0,lastPayID=0,counts={}}
  local r=state.role
  r.accuTb=r.accuTb or 0;r.payFlag=r.payFlag or 0;r.vipAward=r.vipAward or 0
  -- Starting diamonds and battle/login rewards never become purchase credit.
  updateVip(r)
  return true
end

function P.quote(state,id)
  local item=assert(P.product(id),'此免费购买档位不存在')
  -- Original Android IsShowDoubleDesc enables these three first-purchase offers.
  local first=(id==6 or id==7 or id==9) and not P.has(state.role.payFlag,id)
  return item.Diamond+(first and item.Diamond or 0),item.Cost*10,first
end

local function messages(O,state,payID)
  local p=card_cs_pb;local r=state.role
  local out=O.propertyMessages(r)
  -- PROPERTY must precede VIP_LEVEL: original VIP listeners read accuTb.
  out[#out+1]=O.response(p.ATTR_UPDATE,'attr',{attrs={
    {type=p.LEADERSHIP,val=r.leaderShip},{type=p.STORAGE_LIMIT,val=require('offline/Inventory').protocolCapacity},
    {type=p.FRD_LIMIT,val=r.frdLimit},{type=p.VIP_LEVEL,val=r.vipLevel}}})
  if payID then
    out[#out+1]=O.response(p.MARKET,'market',{cmd=p.CARD_MARKET_RECHARGE})
    out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.PAY_NOTIFY,payID=payID,
      payFlag=r.payFlag,monthVipEndTime=r.monthVipEndTime or 0,weekVipEndTime=r.weekVipEndTime or 0})
  end
  return out
end

-- A purchase touches only role scalars and the purchase ledger, so it edits them in
-- place against a small scalar snapshot instead of deep-copying the whole save. The
-- enclosing request transaction also holds a full rollback image; the snapshot keeps a
-- direct (non-transactional) caller safe as well. `event` tells the save hook that no
-- cards were added, so the request boundary can skip the full bag reconciliation.
local function finish(O,event,out,rollback)
  local ok,err=pcall(O.save,event)
  if not ok then rollback();error(err)end
  for _,msg in ipairs(out)do O.emit(msg)end
end

function P.buy(O,req)
  local id,serial=req.payID,req.ver
  assert(P.product(id),'此免费购买档位不存在')
  assert(req.Sessionid=='offline-purchase-v1','请从免费购买页面选择档位')
  local ledger=O.state.purchases
  assert(serial>0 and serial==math.floor(serial),'购买流水号无效')
  if serial==ledger.lastSerial then
    assert(id==ledger.lastPayID,'重复购买流水对应的档位不一致')
    for _,msg in ipairs(messages(O,O.state,id))do O.emit(msg)end
    return -- Retry sends current absolute balances, without another grant/save.
  end
  assert(serial==ledger.lastSerial+1,'购买请求已过期，请重新选择档位')
  local r=O.state.role
  local key=tostring(id)
  local snap={tb=r.tb,accuTb=r.accuTb,payFlag=r.payFlag,vipLevel=r.vipLevel,
    leaderShip=r.leaderShip,bagLimit=r.bagLimit,storageLimit=r.storageLimit,frdLimit=r.frdLimit,
    lastSerial=ledger.lastSerial,lastPayID=ledger.lastPayID,
    hasCount=ledger.counts[key]~=nil,count=ledger.counts[key] or 0}
  local function rollback()
    r.tb=snap.tb;r.accuTb=snap.accuTb;r.payFlag=snap.payFlag;r.vipLevel=snap.vipLevel
    r.leaderShip=snap.leaderShip;r.bagLimit=snap.bagLimit
    r.storageLimit=snap.storageLimit;r.frdLimit=snap.frdLimit
    ledger.lastSerial=snap.lastSerial;ledger.lastPayID=snap.lastPayID
    ledger.counts[key]=snap.hasCount and snap.count or nil
  end
  local diamonds,credit=P.quote(O.state,id)
  require('offline/DiamondBalance').check(r.tb+diamonds)
  require('offline/DiamondBalance').check(r.accuTb+credit)
  r.tb=r.tb+diamonds;r.accuTb=r.accuTb+credit
  if not P.has(r.payFlag,id)then r.payFlag=r.payFlag+2^(id-1)end
  updateVip(r)
  ledger.lastSerial=serial;ledger.lastPayID=id
  ledger.counts[key]=(ledger.counts[key] or 0)+1
  local out=messages(O,O.state,id) -- Construct all protobuf fields before saving.
  finish(O,{kind='purchase',payID=id,collectionDelta=true,cards={}},out,rollback)
end

function P.claimVip(O,level)
  local desc=assert(card_vip_desc[level],'VIP 礼包等级无效')
  assert(level>=1 and level<=O.state.role.vipLevel,'尚未达到该 VIP 等级')
  assert(desc.CardID~=0 or desc.By>0 or desc.XpCardNum>0 or (desc.ExTb2Add or 0)>0,
    '此等级未配置礼包')
  local p=card_cs_pb
  if P.has(O.state.role.vipAward,level)then
    O.emit(O.response(p.MISC,'cardMisc',{cmd=p.VIP_AWARD,vipAward=O.state.role.vipAward}))
    return
  end
  -- In-place, like P.buy. This path does append cards, so the snapshot also records the
  -- card count and the instance high-water; the appended cards are handed to the save
  -- hook as a collection delta instead of relying on a full bag rescan.
  local r=O.state.role
  local cardsBefore=#O.state.cards
  local highBefore=r.maxCardInstID
  local nextBy=require('offline/GoldBalance').check(r.by+desc.By)
  local nextTb=require('offline/DiamondBalance').check(r.tb+(desc.ExTb2Add or 0))
  local snapBy,snapTb,snapAward=r.by,r.tb,r.vipAward
  local added={}
  local function rollback()
    for i=#O.state.cards,cardsBefore+1,-1 do O.state.cards[i]=nil end
    r.by=snapBy;r.tb=snapTb;r.vipAward=snapAward;r.maxCardInstID=highBefore
  end
  local function add(id,count,cardLevel)
    if id==0 or count==0 then return end
    local h=assert(card_hero_desc[id],'VIP 礼包卡牌配置不存在')
    assert(cardLevel>=1 and cardLevel<=h.MaxLevel,'VIP 礼包卡牌等级无效')
    for i=1,count do
      local c=O.card(id,cardLevel,require('offline/CardInstances').allocate(O.state))
      c.hp=math.floor(h.InitHP+cardLevel*h.HPGrow/1000)
      c.atk=math.floor(h.InitAtk+cardLevel*h.AtkGrow/1000)
      O.state.cards[#O.state.cards+1]=c;added[#added+1]=c
    end
  end
  add(desc.CardID,1,desc.CardLevel)
  add(desc.XpCardID,desc.XpCardNum,1)
  r.by=nextBy;r.tb=nextTb;r.vipAward=r.vipAward+2^(level-1)
  local out={}
  for _,c in ipairs(added)do out[#out+1]=O.response(p.INSERT,'cardInsert',{card=c})end
  for _,m in ipairs(O.propertyMessages(r))do out[#out+1]=m end
  out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.VIP_AWARD,vipAward=r.vipAward})
  finish(O,{kind='vipAward',collectionDelta=true,cards=added},out,rollback)
end

return P
