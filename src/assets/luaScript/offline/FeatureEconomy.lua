-- Shared v27 transaction envelope and existing resource accounts. No new currency.
local E={version=1,maxBatch=1000}
local T=require('offline/Tasks')
local bindings=setmetatable({},{__mode='k'})
local upgrades=setmetatable({},{__mode='k'})
function E.bindUpgrade(req,plan)
  local p=card_cs_pb;local q=req.msg2s
  assert(q.type==p.RUNE and q.rune.cmd==p.RUNE_LVUP or q.type==p.FOFA and q.fofa.cmd==p.FOFA_LVUP,
    '一键升级请求类型无效')
  assert(not bindings[req] and not upgrades[req] and type(plan.signature)=='string','一键升级请求已绑定')
  upgrades[req]=T.clone(plan)
end
function E.upgradePlan(req)return upgrades[req]end
local marks=setmetatable({},{__mode='k'})
local consumed=setmetatable({},{__mode='k'})
local issued=0
local delivered,pending={},{}
local loginFloor=0
function E.uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
function E.count(n,max)max=max or E.maxBatch;assert(E.uint(n)and n>0 and n<=max,'操作数量须为合法正整数（单次最多'..max..'）');return n end
function E.points(s,id)return s.missionAwards and s.missionAwards.points and s.missionAwards.points[tostring(id)]or 0 end
function E.point(s,id,delta)
  assert(E.uint(id)and id>0,'积分账户无效')
  local value=E.points(s,id)+delta;assert(E.uint(value),'积分不足或超出协议范围')
  s.missionAwards.points=s.missionAwards.points or {};s.missionAwards.points[tostring(id)]=value
end
function E.score(s,id,delta)
  require('restable/card_scoredesc');assert(card_scoredesc[id],'道具配置不存在')
  local key=tostring(id);local value=(s.scores[key]or 0)+delta
  assert(E.uint(value),'道具不足或超出协议范围：'..tostring(id));s.scores[key]=value
end
function E.money(s,key,delta)
  assert(key=='by'or key=='tb','货币类型无效');local n=s.role[key]+delta
  assert(key=='by'and require('offline/GoldBalance').valid(n)or key=='tb'and require('offline/DiamondBalance').valid(n),key=='tb'and '钻石不足或超出精确整数范围'or '金币不足或超出精确整数范围');s.role[key]=n
end
function E.card(O,id,n)
  E.count(n);assert(card_hero_desc[id],'合成结果卡牌不存在')
  for i=1,n do local c=O.card(id,1,require('offline/CardInstances').allocate(O.state));O.state.cards[#O.state.cards+1]=c end
end
function E.handles(req)
  local p=card_cs_pb;local q=req.msg2s
  if q.type==p.GUILD then return require('offline/LocalGuild').handles(q.guild)end
  if q.type==p.SIGNIN or q.type==p.DREAM then return true end
  if q.type==p.CHANGE and q.change.cmd==p.CONVERT then return true end
  if q.type==p.MISC and q.cardMisc.cmd==p.OPENBOX and q.cardMisc.openBox.pointType==0 then return true end
  return q.type==p.BOSS or q.type==p.PRACTICE or q.type==p.SKILL_LEARN or q.type==p.RUNE or q.type==p.ARM or q.type==p.HAVOC or(q.type==p.PK and q.pk.type==p.PK_HAVOC)or q.type==p.TOWER or q.type==p.FOFA or q.type==p.JINSHEN or q.type==p.EXSHOP or q.type==p.COMPOSE or q.type==p.TRUMP_CMD
    or q.type==p.TRUMP_CMD_LIST or(q.type==p.MARKET and(q.market.cmd==p.CARD_MARKET_BUY_NIMBUS
      or require('offline/TrumpPurchase').handles(q.market.cmd)))
end
-- Stable scalar projection: never serialize protobuf internals or invent fields.
function E.describe(req)
  local p=card_cs_pb;local q=req.msg2s;local t=q.type;local a={t};local key=tostring(t)
  if t==p.GUILD then return require('offline/LocalGuild').describe(q.guild)end
  if t==p.SIGNIN then return 'signin',tostring(q.signin.cmd)..'/'..tostring(q.signin.accDays)end
  if t==p.CHANGE then return 'cardVoucher',q.change.cmd..'/'..q.change.targetID end
  if t==p.MISC and q.cardMisc.cmd==p.OPENBOX then return 'nineOpenBox',q.cardMisc.cmd..'/'..q.cardMisc.openBox.isAllOpen..'/'..q.cardMisc.openBox.pointType end
  local function add(...)for _,v in ipairs({...})do a[#a+1]=tostring(v)end end
  if t==p.DREAM then add(q.dream.cmd,q.dream.buffIndex);key='dreamTrial'
  elseif t==p.BOSS then add(q.boss.cmd,q.boss.bossID,require('offline/WorldBoss').action(req));key='worldBoss:'..q.boss.bossID
  elseif t==p.PRACTICE then
    local r=q.practice;key='practice';add(r.cmd)
    if r.cmd==p.PRAC_UPGRADE then add(r.upgrade.prac_value,r.upgrade.prac_times)
    elseif r.cmd==p.PRAC_BUY then add(r.buyCount)
    elseif r.cmd==p.PRAC_EXCHG then add(r.exchg.scoreid,r.exchg.num)
    elseif r.cmd==p.PRAC_EXCHG_BATCH then add(r.exchgbatch.exchgtype)end
  elseif t==p.SKILL_LEARN then
    local q=q.skillLearn;add(q.cmd);key='powerField'
    if q.cmd==p.SKILL_DICE then add(q.diceOldSkill)
    else local r=q.cmd==p.SKILL_STUDY and q.learn or(q.cmd==p.SKILL_REPLACE and q.replace or q.active);add(r.instID,r.pos)end
  elseif t==p.RUNE then
    local r=q.rune;add(r.cmd);key='rune'
    local function rune(v)add(v.type,v.runeID,v.characterID)end
    if r.cmd==p.RUNE_WEAR then add(r.wear.targetCharacterID);rune(r.wear.rune)
    elseif r.cmd==p.RUNE_LVUP then add(r.upLevel.upLevel);rune(r.upLevel.rune)
    elseif r.cmd==p.RUNE_DECOMPOSE then add(r.decompose.num);rune(r.decompose.rune)
    elseif r.cmd==p.RUNE_LEARN_REFRESH then add(r.learnRefresh.learnType,r.learnRefresh.num);rune(r.learnRefresh.rune)
    elseif r.cmd==p.RUNE_EXCHANGE then add(r.exchange.srcCharacterID,r.exchange.dstCharacterID)
    elseif r.cmd~=p.RUNE_DECOMPOSE_BATCH then rune(r.rune)end
  elseif t==p.ARM then
    local f=q.arm;add(f.type);key='equipment'
    if f.type==p.ARM_OP_SELL then add(f.sell.id,f.sell.num)
    elseif f.type==p.ARM_OP_WEAR then add(f.wear.id,f.wear.pos)
    elseif f.type==p.ARM_OP_UPGRADE then add(f.upgrade.id)
    elseif f.type==p.ARM_OP_LVUP then add(f.lvup.id,f.lvup.pos,f.lvup.num)
    elseif f.type==p.ARM_OP_UPCLASS then add(f.upclass.id,f.upclass.pos)
    elseif f.type==p.ARM_OP_MAKE or f.type==p.ARM_OP_MAKE_ONEKEY then add(f.make.id)end
  elseif t==p.FOFA then
    local f=q.fofa;add(f.cmd)
    if f.cmd==p.FOFA_LVUP then add(f.lvup.characterID,f.lvup.bookID,f.lvup.num);key=key..':'..f.lvup.characterID
    elseif f.cmd==p.FOFA_COMPOSE then add(f.compose.bookID,f.compose.count)
    elseif f.cmd==p.FOFA_DECOMPOSE then add(f.decompose.bookID,f.decompose.num)
    elseif f.cmd==p.FOFA_CHANGE then add(f.change.scoreid,f.change.num)end
  elseif t==p.JINSHEN then
    local r=q.jinshen;add(r.cmd);key='jinshen'
    if r.cmd==p.JINSHEN_LVUP then
      add(r.lvup.prof)
      local rows={};local list=r.lvup.list
      for i=1,#list do local it=list[i];rows[#rows+1]=tostring(it.scoreID)..'='..tostring(it.scoreValue)end
      table.sort(rows);add(table.concat(rows,','))
    elseif r.cmd==p.JINSHEN_SPEC_LVUP then add(r.specLvup.id)
    else add('?')end
  elseif t==p.EXSHOP then
    local f=q.exshop;add(f.cmd);local b=f.cmd==p.EXSHOP_GET and f.get or(f.cmd==p.EXSHOP_EXCHG and f.exchg or f.refresh)
    add(b.ShopType);key=key..':'..b.ShopType
    if f.cmd==p.EXSHOP_EXCHG then add(b.ID,b.Pos,b.Count)end
  elseif t==p.COMPOSE then local c=q.compose;add(c.ID,c.num,c.numReplacer,c.count);key=key..':'..c.ID
  elseif t==p.TRUMP_CMD then local c=q.trump;add(c.cmd,c.trump.id,c.trump.level,c.convert.id,c.convert.num)
    key=key..':'..c.trump.id..':'..c.convert.id
  elseif t==p.TRUMP_CMD_LIST then add(q.trumpList.cmd);for _,v in ipairs(q.trumpList.convertList)do add(v.id,v.num)end
  elseif t==p.HAVOC then add(q.havoc.cmd,q.havoc.team.mapid,q.havoc.team.nodeid,q.havoc.awd.nodeid,q.havoc.sweep.mapid);key='havoc'
  elseif t==p.PK and q.pk.type==p.PK_HAVOC then
    add(q.pk.type,q.pk.havoc.mapid,q.pk.havoc.nodeid,q.pk.cardArray.leaderInst);key='havoc'
    local rows={};for _,m in ipairs(q.pk.cardArray.members)do rows[#rows+1]={id=m.instID,pos=m.arrayPos}end
    table.sort(rows,function(a,b)return a.pos==b.pos and a.id<b.id or a.pos<b.pos end)
    for _,m in ipairs(rows)do add(m.id,m.pos)end
  elseif t==p.TOWER then add(q.tower.cmd,q.tower.missionID)
  elseif t==p.MARKET then
    if require('offline/TrumpPurchase').handles(q.market.cmd)then
      add(q.market.cmd,q.market:HasField('buyTrumpTimes')and 'present'or 'absent',q.market.buyTrumpTimes);key='trumpMarket'
    else add(q.market.cmd,q.market.nimbus.id);key=key..':nimbus'end
  end
  local upgrade=upgrades[req]
  if upgrade then add('upgrade-max',upgrade.signature)end
  return key,table.concat(a,'/')
end
function E.attach(O,req,serial)
  if bindings[req]then return bindings[req].serial end
  local l=O.state and O.state.featureOps;local key,fingerprint=E.describe(req)
  if not serial then issued=math.max(issued,l and l.lastSerial or 0)+1;serial=issued end
  assert(E.uint(serial)and serial>0,'操作编号无效')
  local shopGeneration
  if req.msg2s.type==card_cs_pb.EXSHOP and req.msg2s.exshop.cmd~=card_cs_pb.EXSHOP_GET then
    local f=req.msg2s.exshop;local b=f.cmd==card_cs_pb.EXSHOP_EXCHG and f.exchg or f.refresh
    local shop=O.state and O.state.exchangeShops and O.state.exchangeShops[tostring(b.ShopType)]
    shopGeneration=shop and shop.generation
    if b.ShopType==card_cs_pb.EXSHOP_CAMPFIGHT then shopGeneration=require('offline/RuneShop').clientGeneration(req)or shopGeneration end
  end
  local h=O.state and O.state.havocOffline
  local trumpGeneration,trumpRevision
  if req.msg2s.type==card_cs_pb.MARKET and require('offline/TrumpPurchase').handles(req.msg2s.market.cmd)then
    trumpGeneration,trumpRevision=require('offline/TrumpPurchase').binding(O,req)
  end
  local powerFieldRevision
  if req.msg2s.type==card_cs_pb.SKILL_LEARN then powerFieldRevision=require('offline/PowerField').binding(O,req)end
  local bossEpoch,bossRevision,bossAction
  if req.msg2s.type==card_cs_pb.BOSS then
    local boss=require('offline/WorldBoss');bossEpoch,bossRevision=boss.identity(O.state,req.msg2s.boss.bossID);bossAction=boss.action(req)
  end
  local dreamDay,dreamRevision
  if req.msg2s.type==card_cs_pb.DREAM then dreamDay,dreamRevision=require('offline/DreamTrial').binding(O)end
  bindings[req]={dreamDay=dreamDay,dreamRevision=dreamRevision,bossEpoch=bossEpoch,bossRevision=bossRevision,bossAction=bossAction,serial=serial,key=key,fingerprint=fingerprint,shopGeneration=shopGeneration,powerFieldRevision=powerFieldRevision,
    trumpGeneration=trumpGeneration,trumpRevision=trumpRevision,
    runeRevision=O.state and O.state.runeRevision or 0,
    havocRound=h and h.round or 1,havocRevision=h and h.revision or 0};return serial
end
function E.binding(req)return bindings[req]end
local function mark(msg,data)marks[msg]=data;return msg end
function E.metadata(msg)return marks[msg]end
local function replyMark(O,msg,key,serial)
  local data={kind='reply',key=key,serial=serial}
  if msg.msg2c.type==card_cs_pb.DREAM and O.state.dreamTrial then
    data.dreamDay=O.state.dreamTrial.day;data.dreamRevision=O.state.dreamTrial.revision
  end
  if key=='trumpMarket'and O.state.trumpPurchase then
    data.trumpGeneration=O.state.trumpPurchase.generation;data.trumpRevision=O.state.trumpPurchase.revision
  end
  return mark(msg,data)
end
function E.accept(msg,consumer)
  local m=marks[msg];if not m then return true end
  local used=consumed[msg]or {};if used[consumer]then return false end
  local s=Offline.state
  if m.kind=='reply'then
    if m.dreamDay then
      local l=s.dreamTrial
      if not l or l.day~=m.dreamDay or l.revision~=m.dreamRevision then return false end
    end
    if m.serial<=loginFloor then return false end
    if not s.featureOps or s.featureOps.latest[m.key]~=m.serial then return false end
    local key=consumer..':'..m.key
    if (delivered[key]or 0)>=m.serial then return false end
    delivered[key]=m.serial
    if pending[m.key]==m.serial then pending[m.key]=nil end
  elseif m.kind=='score'then if(s.scores[tostring(m.id)]or 0)~=m.value then return false end
  elseif m.kind=='points'then if E.points(s,m.id)~=m.value then return false end
  elseif m.kind=='property'then if s.role.by~=m.by or s.role.tb~=m.tb or s.role.accuTb~=m.accuTb then return false end
  elseif m.kind=='insert'then
    local c=Offline.find(m.id);if not c then return false end
    -- A stale INSERT must never restore consumed cards or old strengthened stats.
    local v=msg.msg2c.cardInsert.card
    if c.resID~=v.resID or c.level~=v.level or c.xp~=v.xp or c.hp~=v.hp or c.atk~=v.atk then return false end
  end
  used[consumer]=true;consumed[msg]=used;return true
end
function E.onLogin(O)
  delivered={};pending={}
  loginFloor=O.state.featureOps and O.state.featureOps.lastSerial or 0
  -- Object-marked replies cannot survive the native process. The persistent
  -- high-water serial still rejects saved/reconstructed old request envelopes.
end
function E.clientBegin(O,req)
  local p=card_cs_pb
  if req.msg2s.type==p.DREAM and(req.msg2s.dream.cmd==p.DREAM_INFO or req.msg2s.dream.cmd==p.DREAM_TOP)then return true end
  if req.msg2s.type==p.BOSS and req.msg2s.boss.cmd==p.BOSS_INFO then return true end
  if req.msg2s.type==p.EXSHOP and req.msg2s.exshop.cmd==p.EXSHOP_GET then return true end
  if req.msg2s.type==p.HAVOC and(req.msg2s.havoc.cmd==p.HAVOC_GET_INFO or req.msg2s.havoc.cmd==p.HAVOC_GET_MATCH_TEAM)then return true end
  if req.msg2s.type==p.TOWER and req.msg2s.tower.cmd==p.TOWER_INFO then return true end
  E.attach(O,req);local b=bindings[req]
  if pending[b.key]then return false end
  pending[b.key]=b.serial;return true
end
function E.release(req)
  if req.msg2s.type==card_cs_pb.RUNE then require('offline/RuneBuyClient').failure(req)end
  if req.msg2s.type==card_cs_pb.PRACTICE then require('offline/PracticeClient').failure()end
  if req.msg2s.type==card_cs_pb.SKILL_LEARN and cardpowerfield and cardpowerfield.offlineFailure then cardpowerfield.offlineFailure()end
  if req.msg2s.type==card_cs_pb.MARKET and require('offline/TrumpPurchase').handles(req.msg2s.market.cmd)
    and TrumpBusinessLogic and TrumpBusinessLogic.offlineFailure then TrumpBusinessLogic.offlineFailure()end
  if req.msg2s.type==card_cs_pb.ARM then require('offline/Equipment').release()end
  if req.msg2s.type==card_cs_pb.HAVOC or(req.msg2s.type==card_cs_pb.PK and req.msg2s.pk.type==card_cs_pb.PK_HAVOC)then require('offline/Havoc').release()end
  local b=bindings[req];if b and pending[b.key]==b.serial then pending[b.key]=nil end
  if req.msg2s.type==card_cs_pb.FOFA and CardInfoFofa and CardInfoFofa.offlineFailure then CardInfoFofa.offlineFailure()end
end
function E.pointMessages(O,before)
  local out={};local points=O.state.missionAwards.points or {}
  local ids={}
  if before and before.scope then for _,id in ipairs(before.scope.pointIDs)do ids[#ids+1]=id end
  else for id in pairs(points)do ids[#ids+1]=tonumber(id)end;table.sort(ids)end
  for _,id in ipairs(ids)do local value=points[tostring(id)]
    if E.points(before or {},id)~=value then
      out[#out+1]=mark(O.response(card_cs_pb.POINT_CHG,'pointsChg',{pointType=id,pointValue=value}),{kind='points',id=id,value=value})
    end
  end;return out
end
function E.resources(O,before)
  local p=card_cs_pb;local out=E.pointMessages(O,before);local ids={}
  if before.scope then for _,id in ipairs(before.scope.scoreIDs)do ids[#ids+1]=id end
  else for id in pairs(O.state.scores)do ids[#ids+1]=tonumber(id)end;table.sort(ids)end
  for _,id in ipairs(ids)do local value=O.state.scores[tostring(id)]or 0
    if(before.scores[tostring(id)]or 0)~=value then
      out[#out+1]=mark(O.response(p.SCORE_CHG,'cardChg',{scoreID=id,scoreValue=value}),{kind='score',id=id,value=value})
    end
  end
  local old=before.cards
  for _,c in ipairs(before.scope and (before.scope.newCards or {})or O.state.cards)do if not old[c.instID]then
    out[#out+1]=mark(O.response(p.INSERT,'cardInsert',{card=c}),{kind='insert',id=c.instID})
  end end
  local sameMoney=before.scope and before.by==O.state.role.by and before.tb==O.state.role.tb and before.accuTb==O.state.role.accuTb
  for _,m in ipairs(sameMoney and {}or O.propertyMessages(O.state.role))do
    if m.msg2c.type==p.PROPERTY then mark(m,{kind='property',by=O.state.role.by,tb=O.state.role.tb,accuTb=O.state.role.accuTb})end
    out[#out+1]=m
  end;return out
end
function E.run(O,req,action,scope)
  E.attach(O,req);local b=bindings[req];local key,fp=E.describe(req)
  assert(b.key==key and b.fingerprint==fp,'操作内容已改变，请重新点击')
  if req.msg2s.type==card_cs_pb.BOSS then
    local v=require('offline/WorldBoss').record(O.state,req.msg2s.boss.bossID)
    assert(v and v.epoch==b.bossEpoch,'世界领主操作已过期')
  end
  local l=O.state.featureOps
  if l then
    assert(l.version==E.version and E.uint(l.lastSerial)and type(l.latest)=='table','操作记录无效')
    if b.serial<=l.lastSerial then
      local r=l.receipt
      assert(r and r.serial==b.serial and r.fingerprint==fp,'此操作已提交或过期，请重新点击')
      -- No replayed resource notices: original callbacks need only the final ack.
      O.emit(replyMark(O,O.response(r.type,r.field,r.payload),key,b.serial));return
    end
  end
  -- This image is for notification differences, not rollback. The outer
  -- transaction retains the full protected state; copy only consumed fields.
  -- cards is a plain instID set: the previous shape built one {instID=...} table per
  -- card (28k tables on a large save) purely to derive this set one loop later.
  local before
  if scope then
    -- Internal bounded mutation plans for cultivation and rune-shop purchases. The outer
    -- Tasks transaction still retains the complete rollback image.
    -- v92: 金身升级同样是"有界变更计划"（最多 9 种材料 + 舍利 + role.by），镜像只复制这 10 个 score。
    assert(req.msg2s.type==card_cs_pb.FOFA and upgrades[req] or req.msg2s.type==card_cs_pb.BOSS or(req.msg2s.type==card_cs_pb.TOWER and req.msg2s.tower.cmd==card_cs_pb.TOWER_ELITE_AWARD)or req.msg2s.type==card_cs_pb.PRACTICE or req.msg2s.type==card_cs_pb.RUNE or req.msg2s.type==card_cs_pb.JINSHEN or
      (req.msg2s.type==card_cs_pb.EXSHOP and req.msg2s.exshop.cmd==card_cs_pb.EXSHOP_EXCHG
      and req.msg2s.exshop.exchg.ShopType==card_cs_pb.EXSHOP_CAMPFIGHT),'不支持此操作的精简通知范围')
    before={scope=scope,scores={},cards={},missionAwards={points={}},by=O.state.role.by,tb=O.state.role.tb,accuTb=O.state.role.accuTb}
    for _,id in ipairs(scope.scoreIDs)do before.scores[tostring(id)]=O.state.scores[tostring(id)]or 0 end
    for _,id in ipairs(scope.pointIDs)do before.missionAwards.points[tostring(id)]=E.points(O.state,id)end
  else
    before={scores=T.clone(O.state.scores),cards={},missionAwards={points=T.clone(O.state.missionAwards.points or{})}}
    for _,c in ipairs(O.state.cards)do before.cards[c.instID]=true end
  end
  local result=action(b)
  assert(result and result.type and result.field and result.payload,'操作回包无效')
  l=l or {version=E.version,lastSerial=0,latest={}};O.state.featureOps=l
  l.lastSerial=b.serial;l.latest[key]=b.serial
  l.receipt={serial=b.serial,fingerprint=fp,type=result.type,field=result.field,payload=T.clone(result.payload)}
  local out=E.resources(O,before)
  for _,m in ipairs(result.messages or {})do out[#out+1]=m end
  out[#out+1]=replyMark(O,O.response(result.type,result.field,result.payload),key,b.serial)
  O.save(result.event)
  if O.taskTransaction then O.taskTransaction.featurePoints=true end
  for _,m in ipairs(out)do O.emit(m)end
end
return E

