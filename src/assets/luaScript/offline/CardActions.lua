-- Bag-only sale and shared consumption guards. Prices come from CardObject's
-- original hero-table formula, not the unrelated decomposition recipes.
local A={version=1}
local I=require('offline/Inventory')
local T=require('offline/Tasks')
local replies=setmetatable({},{__mode='k'})
local resourceReplies=setmetatable({},{__mode='k'})
local delivered={};local floors={sale=0,upgrade=0}
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
function A.context(O,index)
  local ctx={index=index or I.index(O.state),inTeam={}}
  for _,m in ipairs(O.state.team)do ctx.inTeam[m.instID]=true end
  ctx.inTeam[O.state.leader or 0]=true
  return ctx
end
-- Sale guards share the account instance index and snapshot occupied IDs once.
-- The context lasts one synchronous selection/submission, never across frames.
function A.saleContext(O)
  local C=require('offline/CardIndex')
  local index=setmetatable({},{__index=function(t,id)
    local card=C.find(O.state,id,'cards');local where='cards'
    if not card then card=C.find(O.state,id,'warehouse');where='warehouse' end
    if card then local e={card=card,location=where};rawset(t,id,e);return e end
  end})
  local ctx=A.context(O,index)
  for _,team in pairs(TeamManager and TeamManager.teamList or{})do
    for _,id in pairs(team.teammemberList or{})do if type(id)=='number'and id>0 then ctx.inTeam[id]=true end end
    for id,value in pairs(team.teammemberListHash or{})do if id==value and id>0 then ctx.inTeam[id]=true end end
  end
  return ctx
end
local function guard(owner,name,id)
  if owner and type(owner[name])=='function'then return owner[name](owner,id)==true end
  return false
end
function A.eligible(O,id,target,ctx)
  ctx=ctx or A.context(O)
  local e=ctx.index[id]
  if not e or e.location~='cards' then return false,'卡牌不在背包中；仓库卡请先取出' end
  if id==target then return false,'目标卡不能作为材料' end
  if ctx.inTeam[id] then return false,'上阵卡或队长不能被消耗' end
  if O.isCardLocked(id) or guard(CardLogic,'isLocked',id)then return false,'锁定卡不能被消耗' end
  if O.isCardInOtherTeam(id) or guard(TeamSystem,'IsInTeam',id)
    or guard(TeamManager,'IsInPVPDefTeam',id) or guard(TeamManager,'IsInWorldPVPDefTeam',id)then
    return false,'其他队伍中的卡牌不能被消耗'
  end
  return true
end
function A.requireCard(O,id,target,ctx)
  assert(uint(id)and id>0,'卡牌实例编号无效')
  local ok,why=A.eligible(O,id,target,ctx);assert(ok,why)
  return (ctx or A.context(O)).index[id].card
end
function A.price(card)
  local h=assert(card_hero_desc[card.resID],'卡牌售价配置不存在')
  assert(uint(card.level)and card.level>=1 and card.level<=h.MaxLevel,'卡牌等级无效')
  assert(uint(h.SellBasePrice)and uint(h.SellPriceIndx),'无法确认这张卡的出售价格')
  local value=h.SellBasePrice+h.SellPriceIndx*card.level
  assert(uint(value)and value>0,'原配置售价为零或无效，不能出售')
  return value
end
local function idsKey(ids)
  assert(#ids>0,'请选择卡牌')
  local sorted,seen={},{}
  for _,id in ipairs(ids)do
    assert(uint(id)and id>0,'卡牌实例编号无效')
    assert(not seen[id],'卡牌实例不能重复');seen[id]=true;sorted[#sorted+1]=id
  end
  table.sort(sorted);return table.concat(sorted,':'),seen
end
local function ledger(O,kind)
  local l=O.state[kind=='sale'and 'cardSales' or 'cardUpgrades']
  if l then assert(l.version==A.version and uint(l.serial),'卡牌操作记录无效')end
  return l
end
function A.onLogin(O)
  for _,kind in ipairs({'sale','upgrade'})do local l=ledger(O,kind);floors[kind]=l and l.serial or 0 end
end
function A.reply(O,kind,receipt)
  local p=card_cs_pb
  local msg=kind=='sale'and O.response(p.MARKET,'market',{cmd=p.CARD_MARKET_SELL_HERO,sellInsts={instID=receipt.ids}})
    or O.response(p.UPGRADE,'upgrade',receipt.body)
  replies[msg]={kind=kind,receipt=receipt};return msg
end
function A.accept(msg,consumer)
  if msg.eno~=0 then return true end
  local meta=replies[msg];if not meta then return false end
  local r,kind=meta.receipt,meta.kind;local l=ledger(Offline,kind)
  if not l or l.serial~=r.serial or r.serial<=floors[kind]then return false end
  if kind=='upgrade'then
    local current=Offline.find(r.body.targetCard.instID)
    if not current then return false end
    -- A late upgrade response must not undo a subsequent evolution/move/upgrade.
    for _,key in ipairs({'resID','level','xp','hp','atk','ultiSkillLv','leaderSkillID','activeSkillPos'})do
      if current[key]~=r.body.targetCard[key]then return false end
    end
  end
  local key=kind..':'..consumer;local n=delivered[key]or 0
  if r.serial<=n then return false end
  delivered[key]=r.serial;return true
end
function A.sell(O,q)
  local ids={};for _,id in ipairs(q.cardInstIDList.instID)do ids[#ids+1]=id end
  local key,seen=idsKey(ids);local l=ledger(O,'sale')
  if l and l.last.key==key then
    local index=I.index(O.state)
    for _,id in ipairs(ids)do assert(not index[id],'已出售实例编号被复用，已拒绝重复出售')end
    O.emit(A.reply(O,'sale',l.last));return
  end
  local total=0;local ctx=A.saleContext(O)
  for _,id in ipairs(ids)do total=total+A.price(A.requireCard(O,id,nil,ctx))end
  local gold=O.state.role.by+total
  -- This is the original sell-confirm dialog's signed-gold ceiling.
  require('offline/GoldBalance').check(gold)
  local serial=(l and l.serial or 0)+1;assert(uint(serial),'出售记录超出范围')
  local receipt={key=key,serial=serial,ids=ids,gold=total}
  local reply=A.reply(O,'sale',receipt)
  local role=T.clone(O.state.role);role.by=gold
  local props=O.propertyMessages(role)
  local kept={};for _,c in ipairs(O.state.cards)do if not seen[c.instID]then kept[#kept+1]=c end end
  O.state.cards=kept;O.state.role.by=gold
  O.state.cardSales={version=A.version,serial=serial,last=receipt}
  O.save() -- Tasks' outer transaction commits after every notification is built.
  for _,m in ipairs(props)do O.emit(m)end
  -- Original sellInsts consumers remove cards and refresh all bag/sell lists.
  O.emit(reply)
end
function A.upgradeKey(q)
  local ids={};for _,v in ipairs(q.consumeCardIDs)do ids[#ids+1]=v.instID end
  local key=idsKey(ids)
  assert(uint(q.targetCardID.instID)and q.targetCardID.instID>0,'强化目标编号无效')
  return q.targetCardID.instID..'/'..key,ids
end
function A.replayUpgrade(O,q)
  local key,ids=A.upgradeKey(q);local l=ledger(O,'upgrade')
  if l and l.last.key==key then
    local ctx=A.context(O)
    for _,id in ipairs(ids)do assert(not ctx.index[id],'已吞噬实例编号被复用')end
    assert(O.find(q.targetCardID.instID),'原强化目标已不在背包中')
    O.emit(A.reply(O,'upgrade',l.last));return true
  end
  return false
end
function A.upgradeReply(O,q,body,skillTraining)
  local key=A.upgradeKey(q);local l=ledger(O,'upgrade');local serial=(l and l.serial or 0)+1
  assert(uint(serial),'强化记录超出范围')
  local receipt={key=key,serial=serial,body=T.clone(body),skillTraining=T.clone(skillTraining)}
  local reply=A.reply(O,'upgrade',receipt)
  O.state.cardUpgrades={version=A.version,serial=serial,last=receipt}
  return reply
end
function A.upgradeProperties(O)
  local current=ledger(O,'upgrade')
  for _,msg in ipairs(O.propertyMessages(O.state.role))do
    resourceReplies[msg]={serial=current.serial,role=T.clone(O.state.role)};O.emit(msg)
  end
end
function A.acceptResource(msg)
  local meta=resourceReplies[msg];if not meta then return true end
  if meta.delivered then return false end
  local l=ledger(Offline,'upgrade')
  if not l or l.serial~=meta.serial or meta.serial<=floors.upgrade then return false end
  -- Only notifications emitted by UPGRADE enter this gate. An older gold/AP/XP
  -- snapshot must not undo resources changed by later, unrelated operations.
  for _,k in ipairs({'by','tb','accuTb','level','xp','ap','leaderShip','bagLimit','storageLimit','frdLimit'})do
    if Offline.state.role[k]~=meta.role[k]then return false end
  end
  meta.delivered=true
  return true
end
return A
