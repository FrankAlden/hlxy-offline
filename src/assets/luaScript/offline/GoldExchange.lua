-- Original counter and sequential diamond prices; explicit offline yield policy.
local G={version=1,rules={goldPerUse=100000000,critFactor=1,
  tailPrice='last_original_row',protocolMaximum=4294967295}}
-- No confirmed server yield/level/critical formula is present in this APK.
-- Fixed yield and no random critical are OFFLINE choices, not official formulas.
local T=require('offline/Tasks')
require('restable/card_counter');require('uilogic/business/card_gold_price')
local bindings=setmetatable({},{__mode='k'})
local replies=setmetatable({},{__mode='k'})
local issued,delivered=0,0
local function uint(n)return type(n)=='number' and n>=0 and n%1==0 and n<=4294967295 end
function G.limit()
  -- uint32 sentinel required by buyGoldCheck/counter. No gameplay daily quota.
  return G.rules.protocolMaximum
end
function G.price(index)
  assert(uint(index)and index>0,'点金报价编号超出原协议范围')
  local last=#card_gold_price;assert(last>0,'点金价格表为空')
  assert(index<=last or G.rules.tailPrice=='last_original_row','未支持的点金续价规则')
  local row=assert(card_gold_price[math.min(index,last)],'点金价格表缺项')
  assert(uint(row.Price)and row.Price>0,'点金钻石价格无效')
  return row.Price
end
function G.refresh(O)
  local day=T.day(T.now(O));local l=O.state.goldExchange;local changed=false
  if l==nil then
    l={version=G.version,lastSerial=0,daily={day=day,bought=0}}
    O.state.goldExchange=l;changed=true
  end
  assert(l.version==G.version and uint(l.lastSerial) and type(l.daily)=='table'
    and uint(l.daily.day) and uint(l.daily.bought),'点金记录无效')
  -- Monotonic day: returning to an earlier date cannot restore cheap tiers.
  if day>l.daily.day then l.daily={day=day,bought=0};changed=true end
  return changed
end
function G.quote(O)
  local n=O.state.goldExchange.daily.bought;local max=G.limit()
  local tb=G.price(math.min(n+1,max))
  assert(uint(tb),'点金钻石价格无效')
  return {bought=n,max=max,tb=tb,gold=G.rules.goldPerUse}
end
function G.counter(O)
  return {item={{ID=card_cs_pb.COUNTER_BUY_GOLD,val=O.state.goldExchange.daily.bought,max=G.limit()}}}
end
function G.onLogin(O)
  delivered=O.state.goldExchange.lastSerial
  return G.quote(O)
end
function G.attach(O,req,serial)
  if not O.state then O.init()end
  if bindings[req]then return bindings[req].serial end
  if not serial then issued=math.max(issued,O.state.goldExchange.lastSerial)+1;serial=issued end
  assert(uint(serial) and serial>0,'点金操作编号无效')
  -- Original request has no nonce. A local envelope preserves request identity;
  -- its serial/count and the committed receipt survive in the save for replays.
  bindings[req]={serial=serial,count=req.msg2s.market.bugGoldNum,
    day=math.max(T.day(T.now(O)),O.state.goldExchange.daily.day)}
  return serial
end
local function response(O,cmd,list,serial)
  local m=O.response(card_cs_pb.MARKET,'market',{
    cmd=cmd,buyGoldCheck=G.quote(O),buyGold=list or {}})
  if serial then replies[m]=serial end
  return m
end
function G.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.market;local l=O.state.goldExchange
  if q.cmd==p.CARD_MARKET_BUY_GOLD_CHECK then
    O.emit(response(O,q.cmd));return
  end
  assert(q.cmd==p.CARD_MARKET_BUY_GOLD,'点金请求类型无效')
  local bound=assert(bindings[req],'点金操作缺少编号，请从原按钮重新操作')
  local n=q.bugGoldNum
  assert(bound.count==n,'点金操作内容已改变')
  if bound.serial==l.lastSerial then
    assert(l.receipt and l.receipt.count==n,'重复点金编号内容不一致')
    O.emit(response(O,q.cmd,l.receipt.results,bound.serial));return
  end
  assert(bound.serial>l.lastSerial,'点金操作已过期，请重新点击')
  assert(bound.day==l.daily.day,'点金日期已变化，请重新查询后点击')
  assert(uint(n) and (n==1 or n==10),'点金次数须为单次或连续十次')
  assert(uint(l.daily.bought+n),'点金累计次数超出原协议范围')
  local cost=0;local results={}
  for i=l.daily.bought+1,l.daily.bought+n do
    local price=G.price(i)
    assert(uint(price),'点金价格无效');cost=cost+price
    results[#results+1]={critFactor=G.rules.critFactor,gold=G.rules.goldPerUse}
  end
  local r=O.state.role
  assert(r.tb>=cost,'钻石不足')
  require('offline/GoldBalance').check(r.by+n*G.rules.goldPerUse)
  r.tb=r.tb-cost;r.by=r.by+n*G.rules.goldPerUse
  l.daily.bought=l.daily.bought+n;l.lastSerial=bound.serial
  l.receipt={count=n,results=results}
  local messages=O.propertyMessages(r)
  messages[#messages+1]=O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters=G.counter(O)})
  messages[#messages+1]=response(O,q.cmd,results,bound.serial)
  O.save({kind='buyGold',count=n})
  for _,m in ipairs(messages)do O.emit(m)end
end
function G.accept(msg)
  local serial=replies[msg]
  if not serial or serial<=delivered then return false end
  delivered=serial;return true
end
function G.buttons()
  if not GainGoldCreateUI or not GainGoldCreateUI.layer then return end
  local enabled=true
  for _,name in ipairs({'btnBuy','btnBuyTen'})do
    local b=GainGoldLayer[name]
    if b then
      -- Original g_disableBtnAction otherwise re-enables btnBuyTen after three
      -- seconds; release the wait state only after the response. Gain animation uses effectNode.
      b:stopAllActions();b:setEnabled(enabled)
    end
  end
end
function G.clientMarket(msg)
  local q=msg.msg2c.market;local p=card_cs_pb
  if q.cmd~=p.CARD_MARKET_BUY_GOLD_CHECK and q.cmd~=p.CARD_MARKET_BUY_GOLD then return false end
  if msg.eno~=0 then G.buttons();return true end
  if q.cmd==p.CARD_MARKET_BUY_GOLD and not G.accept(msg)then return true end
  GainGoldLogic:init(q.buyGoldCheck)
  if not GainGoldCreateUI or not GainGoldCreateUI.layer then return true end
  GainGoldCreateUI:upateGainGoldLayer();G.buttons()
  -- The existing BUY branch plays the original text/animation once.
  return q.cmd==p.CARD_MARKET_BUY_GOLD_CHECK
end
function G.clientRefresh()
  -- Only the gold-exchange day and quote are needed by these buttons.
  require('offline/ViewRefresh').run(Offline,{'goldExchange'},G.refresh)
  GainGoldLogic:init(G.quote(Offline))
  GainGoldCreateUI:upateGainGoldLayer();G.buttons()
end
return G
