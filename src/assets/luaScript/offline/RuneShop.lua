-- v80: original camp-shop rows; user authorized the same numeric prices in diamonds.
-- No original table edits, random draws, additional currency or purchase history.
local R={version=1}
local rows,index,source
local quotes=setmetatable({},{__mode='k'})
local quoteGenerations=setmetatable({},{__mode='k'})
local function uint(v)return type(v)=='number'and v>=0 and v%1==0 and v<=4294967295 end
function R.isShop(id)return id==card_cs_pb.EXSHOP_CAMPFIGHT end
local function catalog()
  require('restable/card_exshop_desc');require('restable/card_scoredesc')
  if source==card_exshop_desc and rows then return rows end
  local C=require('offline/RuneCatalog');local present={}
  for _,d in pairs(card_exshop_desc)do if R.isShop(d.ShopType)then present[d.ItemResID]=true end end
  local n=0
  for _,id in ipairs(C.ids())do local rune=C.get(id)
    if rune.Feature==0 and rune.Stage==1 and not present[id]then
      n=n+1;local d={};for k,v in pairs(assert(card_exshop_desc[5002]))do d[k]=v end
      d.ID=5100+n;d.AwdType=100+n;d.ItemResID=id;d.Name=rune.Name;d.Desc=rune.Desc
      d.Num=1;d.Currency=5000;card_exshop_desc[d.ID]=d
    end
  end
  local list,byID,groups={},{},{}
  for id,d in pairs(card_exshop_desc)do if R.isShop(d.ShopType)then
    assert(d.ID==id and d.ItemType==2 and card_scoredesc[d.ItemResID]and uint(d.Num)and d.Num>0
      and d.CurrencyType==card_cs_pb.CURRENCY_CAMPFIGHT and uint(d.Currency)and d.Currency>0
      and d.RefreshWay=='8'and d.LimitCard==0 and d.NewCard==0 and uint(d.AwdType)and d.AwdType>0,
      '符文商店原配置无效')
    assert(not groups[d.AwdType],'符文商店分组有多个候选，需要核实上架规则')
    local view={};for k,v in pairs(d)do view[k]=v end;view.CurrencyType=card_cs_pb.CURRENCY_TB
    local offers={
      [card_cs_pb.RUNE_BANGOOD_ID]={num=1000,price=500,name='盘古印'},
      [card_cs_pb.RUNE_FAIRY_ID]={num=2000,price=500,name='仙符'},
      [67000002]={num=1000,price=100,name='舍利子'}
    }
    local offer=offers[d.ItemResID]
    if offer then
      view.Num=offer.num;view.Currency=offer.price;view.Name=offer.name..'×'..offer.num
      view.Desc=offer.name..'，每组'..offer.num..'个，售价'..offer.price..'钻石。'
    end
    groups[d.AwdType]=true;list[#list+1]=view;byID[id]=view
  end end
  assert(#list>0,'符文商店商品池为空')
  table.sort(list,function(a,b)return a.AwdType<b.AwdType end)
  rows,index,source=list,byID,card_exshop_desc
  return rows
end
function R.config(id)
  require('restable/card_exshop_desc')
  local d=card_exshop_desc[id];if not d or not R.isShop(d.ShopType)then return d end
  catalog();return index[id]
end
function R.period(now)return math.floor((now+4*3600)/86400)end -- UTC+8, original 04:00
function R.expiry(shop)return (shop.period+1)*86400-4*3600 end
local function shelf()
  local items={};for i,d in ipairs(catalog())do items[i]={ID=d.ID,Pos=i-1,Sold=0}end;return items
end
function R.ensure(O)
  assert(O.state.role.level>=60,'角色达到60级后开放符文商店')
  local T=require('offline/Tasks');local now=math.floor(T.now(O));assert(uint(now),'商店时间无效')
  local list=catalog();local s=O.state
  s.exchangeShops=s.exchangeShops or {};local key=tostring(card_cs_pb.EXSHOP_CAMPFIGHT);local shop=s.exchangeShops[key]
  if not shop then
    shop={version=1,runeShopVersion=R.version,ShopType=card_cs_pb.EXSHOP_CAMPFIGHT,Items=shelf(),
      seed=1,generation=1,period=R.period(now),day=T.day(now),refreshes=0,at=now}
    s.exchangeShops[key]=shop;return shop,true
  end
  assert(shop.version==1 and R.isShop(shop.ShopType)and type(shop.Items)=='table'and #shop.Items<=#list
    and uint(shop.generation)and shop.generation>0 and uint(shop.period)and uint(shop.day)
    and uint(shop.refreshes)and uint(shop.seed)and uint(shop.at),'符文商店存档无效，未重置')
  local expanded=false
  if #shop.Items<#list then
    local old={}
    for i,item in ipairs(shop.Items)do
      assert(index[item.ID]and item.Pos==i-1 and not old[item.ID]and(item.Sold==0 or item.Sold==1),'符文货架无效')
      old[item.ID]=item
    end
    local items={};for i,d in ipairs(list)do items[i]={ID=d.ID,Pos=i-1,Sold=old[d.ID]and old[d.ID].Sold or 0}end
    shop.Items=items;shop.generation=shop.generation+1;expanded=true
  end
  for i,d in ipairs(list)do local item=shop.Items[i]
    assert(item.ID==d.ID and item.Pos==i-1 and(item.Sold==0 or item.Sold==1),'符文商店货架无效，未重置')
  end
  -- A legacy shelf with these exact original identities retains its sold flags.
  -- Changing payment currency never refunds points or reopens bought items.
  local changed=expanded
  if shop.runeShopVersion==nil then shop.runeShopVersion=R.version;changed=true
  else assert(shop.runeShopVersion==R.version,'符文商店存档规则版本无效')end
  now=math.max(now,shop.at)
  local period=R.period(now)
  if period>shop.period then
    assert(shop.generation<4294967295,'符文商店轮次达到上限')
    shop.Items=shelf();shop.generation=shop.generation+1;shop.period=period
    shop.day=T.day(now);shop.at=now;shop.refreshes=0;changed=true
  end
  -- Unexpired reads do not dirty a last-seen timestamp or request another save.
  return shop,changed
end
-- v83: 符文商店手动刷新（用户授权）：50 钻石/次，把 6 格「已售」清零再买一轮。
-- 说明：本商店商品是**固定 6 行**（按 AwdType 排序，无随机池），所以「刷新」= 补货，商品不变。
-- 每日上限由集中政策给出（UnlimitedRules，9999），跨天随 04:00 的 period 重置。
local REFRESH_COST_TB=50
function R.manualRefreshLimit()return 2147483647 end
function R.restock(shop)
 assert(shop.generation<4294967295,'符文商店轮次达到上限')
 shop.Items=shelf();shop.generation=shop.generation+1
 return shop
end
function R.manualRefresh(O)
 local E=require('offline/FeatureEconomy')
 local shop=R.ensure(O)
 E.money(O.state,'tb',-REFRESH_COST_TB)
 shop.refreshes=shop.refreshes+1
 assert(E.uint(shop.refreshes),'刷新次数超出协议范围')
 return R.restock(shop)
end
function R.scope(req)
  local q=req.msg2s.exshop
  if q.cmd~=card_cs_pb.EXSHOP_EXCHG or not R.isShop(q.exchg.ShopType)then return nil end
  local d=R.config(q.exchg.ID);assert(d and R.isShop(d.ShopType),'商品不属于符文商店')
  return {scoreIDs={d.ItemResID},pointIDs={}}
end
function R.bindInfo(info,shop)quoteGenerations[info]=shop.generation end
-- v106: 货架内容等价判定。quoteGenerations 是**按表对象**索引的，而刷新回包里的
-- info 是 FeatureEconomy 用 O.response 从纯数据**重建**出来的副本，永远拿不到绑定；
-- 那份副本内容与当前货架完全一致，却被 acceptClient 判为"过期报价"丢弃，导致紧随其后的
-- FeatureEconomy.accept 不执行、在途标记 pending 永不清（刷新后再也买不了、必须重进游戏）。
-- 这里只增加"逐格 ID/Pos/Sold 完全一致"这一条回退；真过期（货架被换、Sold 不同）仍然拒绝。
function R.sameShelf(info,shop)
  if type(info)~='table'or type(shop)~='table'then return false end
  local a,b=info.Items,shop.Items
  if type(a)~='table'or type(b)~='table'or #a~=#b then return false end
  for i=1,#b do
    local x,y=a[i],b[i]
    if type(x)~='table'or x.ID~=y.ID or x.Pos~=y.Pos or x.Sold~=y.Sold then return false end
  end
  return true
end
function R.acceptInfo(info,shop)
  if not shop then return false end
  if quoteGenerations[info]~=nil then return quoteGenerations[info]==shop.generation end
  return R.sameShelf(info,shop)
end
function R.bindClient(req,info)
  if not R.isShop(req.msg2s.exshop.exchg.ShopType)then return end
  local shop=Offline.state.exchangeShops and Offline.state.exchangeShops[tostring(card_cs_pb.EXSHOP_CAMPFIGHT)]
  assert(shop and R.acceptInfo(info,shop),'商店已刷新，请重新打开后购买')
  -- v106: 内容等价被接受时顺手把它绑到当前代次，使客户端手上那份也成为合法报价
  if quoteGenerations[info]==nil then quoteGenerations[info]=shop.generation end
  quotes[req]=quoteGenerations[info]
end
function R.clientGeneration(req)return quotes[req]end
function R.mark(msg,shop)
  if msg.msg2c.exshop.cmd==card_cs_pb.EXSHOP_GET then R.bindInfo(msg.msg2c.exshop.info,shop)end
  return msg
end
return R
