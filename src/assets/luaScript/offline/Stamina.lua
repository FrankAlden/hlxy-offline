-- One persisted AP clock shared by all debits/grants. UI never mints AP.
local A={version=2,rules={interval=300,perTick=1,prices={card_cs_pb.PRICE_AP},
  pricePolicy='original_base_price_no_unconfirmed_discounts',tailPrice='last_row',
  protocolMaximum=4294967295,manualDebit='first_committed_wave_no_refund'}}
local bindings=setmetatable({},{__mode='k'});local replies=setmetatable({},{__mode='k'})
local issued,delivered=0,0
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
local function T()return require('offline/Tasks')end
function A.now(O)return math.floor(T().now(O))end
function A.limit(role)
  assert(role and card_level_desc[role.level] and card_vip_desc[role.vipLevel],'体力角色配置无效')
  return 100000
end
function A.price(index)
  assert(uint(index)and index>0,'购买次数超出协议范围')
  local list=A.rules.prices;assert(#list>0,'体力价格缺失')
  assert(index<=#list or A.rules.tailPrice=='last_row','体力续价规则未确认')
  local price=list[math.min(index,#list)];assert(uint(price)and price>0,'体力价格无效');return price
end
function A.refresh(O)
  local s,r=O.state,O.state.role;local now=A.now(O);local l=s.stamina;local cap=A.limit(r)
  assert(uint(r.ap),'体力数值无效')
  if not l then
    s.stamina={version=A.version,at=now,remainder=0,paused=r.ap>=cap,ap=r.ap,cap=cap,
      daily={day=T().day(now),bought=0},lastSerial=0,migratedAt=now}
    return true -- Missing old clock starts now, without changing old AP/timer.
  end
  local changed=false
  if l.version==1 then
    -- v1 used one AP per 300 seconds.  Keep the saved timestamp so time elapsed
    -- since the last save is credited by the new rule, but discard the old
    -- five-minute remainder because it has a different unit.
    l.version=A.version;l.remainder=0;l.ap=r.ap;l.cap=cap;l.paused=r.ap>=cap
    changed=true
  end
  assert(l.version==A.version and uint(l.at)and uint(l.remainder)and l.remainder<A.rules.interval
    and uint(l.ap)and uint(l.cap)and type(l.paused)=='boolean'and uint(l.lastSerial)
    and l.daily and uint(l.daily.day)and uint(l.daily.bought),'体力存档记录无效')
  now=math.max(now,l.at)
  local day=T().day(now)
  if day>l.daily.day then l.daily={day=day,bought=0};changed=true end
  if now>l.at then
    -- Last known cap determines past time; new level/VIP cap applies from now.
    if not l.paused then
      local elapsed=l.remainder+now-l.at;local ticks=math.floor(elapsed/A.rules.interval)
      local gain=math.min(ticks*A.rules.perTick,math.max(0,l.cap-l.ap))
      if gain>0 then changed=true end
      r.ap=r.ap+gain;l.remainder=elapsed%A.rules.interval
      if l.ap+gain>=l.cap then l.remainder=0;l.paused=true end
    else l.remainder=0 end
    l.at=now
  end
  if r.ap~=l.ap or cap~=l.cap then changed=true end
  A.reconcile(O)
  return changed
end
function A.reconcile(O)
  local l=O.state.stamina;if not l then return A.refresh(O)end
  local r=O.state.role;local cap=A.limit(r)
  assert(uint(r.ap),'体力数量超出原协议范围')
  if r.ap>=cap then l.paused=true;l.remainder=0
  elseif l.paused then l.paused=false;l.remainder=0;l.at=math.max(l.at,A.now(O))end
  l.ap=r.ap;l.cap=cap
end
function A.timer(O,role)
  local l=O.state.stamina;local r=role or O.state.role
  if r.ap>=A.limit(r)then return 0 end
  if not l or l.paused then return A.rules.interval end
  return math.max(0,A.rules.interval-l.remainder-math.max(0,A.now(O)-l.at))
end
function A.consume(O,cost)
  assert(uint(cost),'副本体力配置无效');assert(O.state.role.ap>=cost,'体力不足')
  O.state.role.ap=O.state.role.ap-cost
  if cost>0 then require('offline/FeatureEconomy').point(O.state,card_cs_pb.POINTS_ACTIVE,cost)end
  A.reconcile(O)
end
function A.cost(id)
  local d=assert(card_pworld_desc[id],'副本不存在');assert(uint(d.ApCost),'副本体力消耗未确认');return d.ApCost
end
function A.begin(O,run,stage)
  if stage~=1 then return end -- An old already-started run is never retro-debited.
  assert(not run.apDebit,'同一挑战不能重复扣体力')
  local cost=A.cost(run.id);A.consume(O,cost)
  run.apDebit={version=1,amount=cost,at=A.now(O)}
end
function A.quote(O)
  local n=O.state.stamina.daily.bought
  return {buyed=n,limit=A.rules.protocolMaximum,price=A.price(math.min(n+1,A.rules.protocolMaximum))}
end
function A.counter(O)return {ID=card_cs_pb.COUNTER_BUY_AP,val=O.state.stamina.daily.bought,max=A.rules.protocolMaximum}end
function A.onLogin(O)delivered=O.state.stamina.lastSerial;return A.quote(O)end
function A.attach(O,req,serial)
  if bindings[req]then return end
  if not O.state then O.init()end
  if not serial then issued=math.max(issued,O.state.stamina.lastSerial)+1;serial=issued end
  assert(uint(serial)and serial>0,'体力购买编号无效')
  bindings[req]={serial=serial,day=math.max(T().day(A.now(O)),O.state.stamina.daily.day)}
end
local function response(O,cmd,serial)
  local msg=O.response(card_cs_pb.MARKET,'market',{cmd=cmd,apBuyParam=A.quote(O)})
  if serial then replies[msg]=serial end;return msg
end
function A.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.market;local l=O.state.stamina
  -- The original AP button has no count field: exactly one full bar per request.
  assert(not q:HasField('bugGoldNum'),'体力购买不接受自定义数量')
  if q.cmd==p.CARD_MARKET_CHECK_BUY_AP then O.emit(response(O,q.cmd));return end
  assert(q.cmd==p.CARD_MARKET_BUY_AP,'体力操作类型错误')
  local bound=assert(bindings[req],'请通过原购买按钮购买体力')
  if bound.serial==l.lastSerial then O.emit(response(O,q.cmd,bound.serial));return end
  assert(bound.serial>l.lastSerial,'体力购买操作已过期')
  assert(bound.day==l.daily.day,'购买日期已变化，请重新确认报价')
  local C=require('offline/MissionCatalog');local first=C.rank(41100201)
  local last=C.rank(C.finished(O.state,1))or 0
  assert(last>=first,'通关普通 2-1 后开放体力购买')
  assert(uint(l.daily.bought+1),'体力购买次数超出原协议范围')
  local price=A.price(l.daily.bought+1);local r=O.state.role;local ap=A.limit(r)
  assert(r.tb>=price,'购买体力所需钻石不足');assert(uint(r.ap+ap),'体力数量超出原协议范围')
  r.tb=r.tb-price;r.ap=r.ap+ap;l.daily.bought=l.daily.bought+1;l.lastSerial=bound.serial
  A.reconcile(O)
  local out=O.propertyMessages(r)
  out[#out+1]=O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters={item={A.counter(O)}}})
  out[#out+1]=response(O,q.cmd,bound.serial)
  O.save({kind='buyAp',count=1})
  for _,m in ipairs(out)do O.emit(m)end
end
function A.clientMarket(msg)
  local p=card_cs_pb;local q=msg.msg2c.market
  if q.cmd~=p.CARD_MARKET_BUY_AP and q.cmd~=p.CARD_MARKET_CHECK_BUY_AP then return false end
  if msg.eno~=0 then return true end
  if q.cmd==p.CARD_MARKET_BUY_AP then
    local serial=replies[msg];if not serial or serial<=delivered then return true end;delivered=serial
  end
  if q.cmd==p.CARD_MARKET_CHECK_BUY_AP then BusinessSystem:SetApParams(q.apBuyParam)end
  return q.cmd==p.CARD_MARKET_CHECK_BUY_AP -- Original success text/event for BUY.
end
function A.clientRefresh()
  A.clientRequest=nil -- A new original confirmation creates a new purchase intent.
  -- A price preflight needs AP recovery/day rollover, not a full heartbeat.
  local before=Offline.state and Offline.state.role.ap
  require('offline/ViewRefresh').run(Offline,{'role','stamina'},A.refresh)
  if before and before~=Offline.state.role.ap then
    for _,msg in ipairs(Offline.propertyMessages(Offline.state.role))do Offline.emit(msg)end
    Offline.schedule()
  end
  BusinessSystem:SetApParams(A.quote(Offline))
end
function A.clientBuy()
  if not A.clientRequest then
    local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.MARKET;q.msg2s.market.cmd=card_cs_pb.CARD_MARKET_BUY_AP
    A.attach(Offline,q);A.clientRequest=q
  end
  return NetEngine:SendMsgToSvr(A.clientRequest)
end
function A.clientTick()
  if not Offline or not Offline.state then return end
  if A.timer(Offline)==0 and Offline.state.role.ap<A.limit(Offline.state.role)then
    local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.HEART_BEAT;Offline.send(q)
  end
  RoleinfoLayer.iLeftTime=A.timer(Offline);RoleinfoLayer.iLastTime=GetServerTime()
  RoleinfoLayer.UpdateLeftTime()
end
return A
