-- Original MARKET Trump purchase: real Score balances, stock and atomic acks.
local P={version=1};local R=require('offline/TrumpPurchaseRules')
local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
require('restable/card_scoredesc');require('restable/card_trump_desc')
local bindings=setmetatable({},{__mode='k'});local shown
local function positive(n)return E.uint(n)and n>0 end
function P.handles(cmd)
  local p=card_cs_pb
  return cmd==p.CARD_MARKET_TRUMP_1 or cmd==p.CARD_MARKET_TRUMP_N
    or cmd==p.CARD_MARKET_TRUMP_REFRESH or cmd==p.CARD_MARKET_TRUMP_QUERY
end
function P.pool()
  require('uilogic/equipNew/score_way_desc')
  local ids,seen={},{}
  for _,d in pairs(card_trump_desc)do
    local s=card_scoredesc[d.ScoreID]
    if d.Level==1 and s and s.Type==card_cs_pb.RES_CARD_SCORE_TRUMP and not seen[s.ID]then
      for i,entry in ipairs(s.OriginMissionID or {})do
        if entry==ScoreWayType.TrumpUniversal and s.PlaceDesc[i]=='商店-商城-混沌精华' then
          ids[#ids+1]=s.ID;seen[s.ID]=true;break
        end
      end
    end
  end
  table.sort(ids);assert(#ids>=R.hotspotCount,'原配置不足三个来源明确的热点精华');return ids
end
function P.giftQuantity(id)
  return R.giftPerPurchase*(id==65040600 and R.rulaiGiftMultiplier or 1)
end
function P.remaining(shop)
  local n=0;for _,item in ipairs(shop.list)do n=n+item.num end;return n
end
function P.info(shop)
  local out={list={}}
  for _,item in ipairs(shop.list)do out.list[#out.list+1]={scoreID=item.scoreID,num=item.num}end
  return out
end
function P.refreshPrice(O)
  -- No reliable offline activity record enables a discount. The original
  -- client activity enum/temporary text alone must not create a permanent sale.
  return card_cs_pb.PRICE_TRUMP_TB_REFRESH
end
local function validate(shop)
  assert(shop.version==P.version and shop.policy==R.version,'热点存档版本无法识别，保留原记录')
  assert(positive(shop.generation)and positive(shop.revision)and E.uint(shop.period)
    and E.uint(shop.at)and positive(shop.seed)and shop.seed<R.modulus
    and E.uint(shop.draws)and E.uint(shop.purchased)and E.uint(shop.refreshes),'热点存档字段无效')
  assert(type(shop.list)=='table'and #shop.list==R.hotspotCount,'热点列表数量无效')
  local allowed={};for _,id in ipairs(P.pool())do allowed[id]=true end
  local seen={}
  for _,item in ipairs(shop.list)do
    assert(allowed[item.scoreID]and not seen[item.scoreID]and E.uint(item.num)
      and item.num<=R.initialStockPerSlot,'热点库存或来源配置无效');seen[item.scoreID]=true
  end
end
local function generate(shop)
  local pool=P.pool();local out={}
  for i=1,R.hotspotCount do
    local index,steps;shop.seed,index,steps=R.next(shop.seed,#pool)
    shop.draws=shop.draws+steps
    out[i]={scoreID=table.remove(pool,index),num=R.initialStockPerSlot}
  end
  shop.list=out;shop.generation=shop.generation+1;shop.revision=shop.revision+1
  assert(E.uint(shop.draws)and E.uint(shop.generation)and E.uint(shop.revision),'热点轮次超出存档范围')
end
-- Free hotspot round: generates a fresh shelf with the verified hotspot-count/stock
-- rule, no TB cost, does NOT consume the paid `refreshes` count or advance the natural
-- period (daily 04:00 still fires), and grants no chaos/hotspot essence. Generation/
-- revision are the round identity so stale bindings are rejected. In-process UI call.
function P.freeRefresh(O)
  local shop=P.ensure(O)
  local g,r=shop.generation,shop.revision
  generate(shop)
  assert(shop.generation==g+1 and shop.revision==r+1,'热点换一轮未推进唯一轮次身份')
  return P.info(shop)
end
function P.ensure(O)
  local now=math.floor(T.now(O));assert(E.uint(now),'热点时间无效')
  local shop=O.state.trumpPurchase
  if not shop then
    shop={version=P.version,policy=R.version,generation=0,revision=0,
      seed=R.seed(O.state.role),draws=0,period=R.period(now),at=now,
      purchased=0,refreshes=0,list={}}
    O.state.trumpPurchase=shop;generate(shop)
  else
    validate(shop);now=math.max(now,shop.at)
    local period=R.period(now)
    if period>shop.period then
      -- Missed periods produce only today's shelf; no accumulating free rewards.
      shop.period=period;generate(shop)
    end
    shop.at=now
  end
  return shop
end
function P.draw(seed,list)
  local total=0;for _,v in ipairs(list)do assert(E.uint(v.num),'热点数量无效');total=total+v.num end
  assert(total>0,'热点已售罄，请刷新热点')
  local nextSeed,roll,steps=R.next(seed,total)
  for _,v in ipairs(list)do
    if roll<=v.num then return v.scoreID,nextSeed,steps end
    roll=roll-v.num
  end
  error('热点库存抽样失败')
end
function P.binding(O,req)
  local b=bindings[req];if b then return b.generation,b.revision end
  local s=O.state and O.state.trumpPurchase;return s and s.generation,s and s.revision
end
function P.clientBind(O,req)
  if req.msg2s.market.cmd==card_cs_pb.CARD_MARKET_TRUMP_QUERY then return true end
  local s=O.state.trumpPurchase
  if s and R.period(math.max(math.floor(T.now(O)),s.at))>s.period then
    local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.MARKET;q.msg2s.market.cmd=card_cs_pb.CARD_MARKET_TRUMP_QUERY
    O.send(q)
    if messagebox then messagebox:create1('今日热点','已到原每日04:00刷新时间，请查看新热点后再次购买。')end
    return false
  end
  assert(shown and s and shown.generation==s.generation and shown.revision==s.revision,
    '热点信息已变更，请重新打开购买页面查询')
  bindings[req]={generation=shown.generation,revision=shown.revision};return true
end
function P.acceptClient(msg)
  if not P.handles(msg.msg2c.market.cmd)then return true end
  if msg.eno~=0 then return true end
  local m=E.metadata(msg);local s=Offline.state.trumpPurchase
  -- Offline acks are delivered as original protobuf objects. Unmarked decoded
  -- stale packets cannot prove a current generation and must not reset a view.
  if not m or not s or m.trumpGeneration~=s.generation or m.trumpRevision~=s.revision then return false end
  local list=msg.msg2c.market.trumpList.list
  if #list~=#s.list then return false end
  for i,v in ipairs(list)do if v.scoreID~=s.list[i].scoreID or v.num~=s.list[i].num then return false end end
  shown={generation=s.generation,revision=s.revision};return true
end
function P.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.market
  assert(P.handles(q.cmd),'法宝购买操作无效')
  assert(O.state.role.level>=R.unlockLevel,'法宝精华购买在玩家60级开放')
  E.run(O,req,function(bound)
    local shop=P.ensure(O);local payload={cmd=q.cmd}
    if q.cmd~=p.CARD_MARKET_TRUMP_QUERY then
      assert(bound.trumpGeneration==shop.generation and bound.trumpRevision==shop.revision,
        '热点或库存已变更，请重新查询后操作')
      if q.cmd==p.CARD_MARKET_TRUMP_REFRESH then
        E.money(O.state,'tb',-P.refreshPrice(O));generate(shop)
        shop.refreshes=shop.refreshes+1;assert(E.uint(shop.refreshes),'热点刷新计数超限')
        shop.receipt={serial=bound.serial,cmd=q.cmd,generation=shop.generation,revision=shop.revision,cost=P.refreshPrice(O)}
      else
        local n=q.cmd==p.CARD_MARKET_TRUMP_1 and 1 or q.buyTrumpTimes
        assert(positive(n)and n<=R.maxBatch,'购买份数须为1至10的整数')
        if q.cmd==p.CARD_MARKET_TRUMP_1 then
          assert(not q:HasField('buyTrumpTimes')or q.buyTrumpTimes==1,'单次购买只接受一份')
        end
        assert(n<=P.remaining(shop),'热点库存不足，请刷新或调整购买份数')
        local cost=n==10 and p.PRICE_TRUMP_TB10 or n*p.PRICE_TRUMP_TB1
        E.money(O.state,'tb',-cost)
        local base=p.TRUMP_FRACTION_REPLACER_ID
        assert(base==65000001 and card_scoredesc[base].Type==p.RES_CARD_SCORE_TRUMP_REPLACER,'混沌法宝精华配置不符')
        local amounts={[base]=R.basePerPurchase*n};local picks={}
        local seedBefore=shop.seed
        for i=1,n do
          local id,seed,steps=P.draw(shop.seed,shop.list);shop.seed=seed;shop.draws=shop.draws+steps
          for _,v in ipairs(shop.list)do if v.scoreID==id then v.num=v.num-1;break end end
          amounts[id]=(amounts[id]or 0)+P.giftQuantity(id);picks[i]=id
        end
        -- One resource group per animation slot (base + at most three gifts).
        -- Ten buys must not create eleven/twenty units for the original ten slots.
        local units={{ID=base,Type=p.ENM_RES_CARDDICE_TYPE_SCORE,Num=amounts[base]}}
        E.score(O.state,base,amounts[base])
        for _,v in ipairs(shop.list)do if amounts[v.scoreID]then
          E.score(O.state,v.scoreID,amounts[v.scoreID])
          units[#units+1]={ID=v.scoreID,Type=p.ENM_RES_CARDDICE_TYPE_SCORE,Num=amounts[v.scoreID]}
        end end
        shop.purchased=shop.purchased+n;shop.revision=shop.revision+1
        assert(E.uint(shop.purchased)and E.uint(shop.revision)and E.uint(shop.draws),'购买计数超限')
        shop.receipt={serial=bound.serial,cmd=q.cmd,generation=shop.generation,revision=shop.revision,
          count=n,cost=cost,base=amounts[base],picks=picks,seedBefore=seedBefore,seedAfter=shop.seed}
        payload.cardDices={Unit=units,remainTimes=P.remaining(shop)}
      end
    end
    payload.trumpList=P.info(shop)
    return {type=p.MARKET,field='market',payload=payload}
  end)
end
return P
