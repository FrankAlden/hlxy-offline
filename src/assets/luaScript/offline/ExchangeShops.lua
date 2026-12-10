-- Prices/currencies/items are original data. Shelf selection is an explicit
-- offline policy: one uniformly sampled row per AwdType group, one buy per slot.
local S={rules={selection='one_uniform_row_per_AwdType',stockPerSlot=1,refreshHour=21,
  equipRefreshPrices={20,50,100},fofaRefresh=card_cs_pb.PRICE_EXSHOP_ACTIVE,
  -- Authorized policy: 神秘商店(equip/ARM)每日刷新次数不限。后端不再按 VIP 上限拒绝；
  -- 已刷新次数继续作为真实统计；客户端显示与按钮也读取此开关，避免 current>limit 出现负剩余。
  armRefreshUnlimited=true,
  -- v66 Authorized policy: 天宫商店(藏宝阁)每日刷新次数上限提升为 9999（原 card_counter 为 10）。
  -- 消耗(50钻石)、商品池、选取规则、每格限购、真实刷新统计全部保持原样。
  skyRefreshUnlimited=true}}
local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
local RuneShop=require('offline/RuneShop')
require('restable/card_exshop_desc')
local CardShop=require('offline/ShopCardCatalog')
local function supported(id)return id==card_cs_pb.EXSHOP_DREAM or id==card_cs_pb.EXSHOP_ACT or id==card_cs_pb.EXSHOP_LADDER or id==card_cs_pb.EXSHOP_GUILD or id==card_cs_pb.EXSHOP_HAVOC or id==card_cs_pb.EXSHOP_ARM or id==card_cs_pb.EXSHOP_FOFABOOK or RuneShop.isShop(id) end
function S.period(now,id)
  if RuneShop.isShop(id)or id==card_cs_pb.EXSHOP_GUILD then return RuneShop.period(now)end
  if id==card_cs_pb.EXSHOP_HAVOC then
    local day=T.day(now);local hour=(now+28800)%86400/3600
    local period=day*4-1
    for i,h in ipairs(require('offline/HavocRules').shopRefreshHours)do if hour>=h then period=day*4+i-1 end end
    return period
  end
  return math.floor((now+28800-S.rules.refreshHour*3600)/86400)
end
-- v66 Authorized policy: 天宫商店(藏宝阁)每日刷新次数上限。原值取 card_counter 的 Limit(=10)；
-- 放开后统一为 UnlimitedRules.cap=9999。后端校验与客户端显示共用此处，避免出现负数剩余。
function S.unlimitedSky()return S.rules.skyRefreshUnlimited end
function S.skyMax()
  require('restable/card_counter')
  local c=assert(card_counter[card_cs_pb.COUNTER_EXSHOP_HAVOC_REFRESH])
  if not S.unlimitedSky() then return c.Limit end
  return 2147483647
end
function S.skyCounter(O)
  require('restable/card_counter');local c=assert(card_counter[card_cs_pb.COUNTER_EXSHOP_HAVOC_REFRESH]);assert(c.Type==1)
  local shop=O.state.exchangeShops and O.state.exchangeShops['2']
  return {ID=c.ID,val=shop and shop.refreshes or 0,max=S.skyMax()}
end
-- v73: 神秘商店(ARM) 专属奖励行。该行不进入常规随机分组（避免变成常驻栏位），
-- 只在刷新货架时以 5% 概率「替换掉一个常规栏位」，因此货架格数与原来完全一致。
-- 其他商店、其他栏位的选取规则不受任何影响。
local BONUS={shop=card_cs_pb.EXSHOP_ARM,awdType=99,chancePercent=10}
-- v73 性能：S.pools 每生成一次货架都要遍历整张 card_exshop_desc(1500+ 行)。最初的写法
-- 每行多做一次 S.isBonus 函数调用，generate 又用 S.bonusRows 把整表再扫一遍，实测把一次
-- 货架生成从 0.059 ms 抬到 0.110 ms(×1.86)。这里合并为同一次扫描：S.pools 顺手把专属行
-- 收进 poolsBonus，generate 直接取用，不再二次整表扫描。
local poolsBonus={}
function S.isBonus(id,d)return id==BONUS.shop and d.AwdType==BONUS.awdType end
function S.bonusRows(id)
  if id~=BONUS.shop then return {} end
  local out={}
  for key,d in pairs(card_exshop_desc)do if S.isBonus(id,d)then out[#out+1]=key end end
  table.sort(out)
  return out
end
function S.pools(id)
  assert(supported(id),'此商店商品池尚未恢复');local groups={}
  local bonus={};local skipBonus=id==BONUS.shop
  for key,d in pairs(card_exshop_desc)do if d.ShopType==id and(id~=card_cs_pb.EXSHOP_ACT or require('offline/Jinbao').allowed[key]) and (id~=card_cs_pb.EXSHOP_ARM or CardShop.allowedArm[key]) and (id~=card_cs_pb.EXSHOP_HAVOC or CardShop.allowedHavoc[key]) then
    if skipBonus and d.AwdType==BONUS.awdType then
      bonus[#bonus+1]=key
    else
      assert(d.AwdType>0 and d.RefreshWay=='8'and d.LimitCard==0 and d.NewCard==0,'该商品存在未支持的上架条件')
      groups[d.AwdType]=groups[d.AwdType]or {};table.insert(groups[d.AwdType],key)
    end
  end end
  table.sort(bonus);poolsBonus=bonus
  for _,list in pairs(groups)do table.sort(list)end;return groups
end
local function generate(shop,id)
  if id==card_cs_pb.EXSHOP_ACT then
    local J=require('offline/Jinbao');shop.Items={}
    for i,key in ipairs(J.ids)do shop.Items[i]={ID=key,Pos=i-1,Sold=0}end
    shop.jinbaoVersion=J.version;shop.generation=shop.generation+1;return
  end
  local groups=S.pools(id);local keys={};for k in pairs(groups)do keys[#keys+1]=k end;table.sort(keys)
  local out={}
  for i,k in ipairs(keys)do
    shop.seed=shop.seed*48271%2147483647
    local list=groups[k];out[#out+1]={ID=list[shop.seed%#list+1],Sold=0,Pos=i-1}
  end
  -- v73: 5% 概率用一个专属行替换掉一个常规栏位。全部取值都来自 shop.seed，
  -- 所以同一个货架在重放/重启后必定复现同一结果；格数与 Pos 编号保持不变。
  -- bonus 复用 S.pools 同一次扫描收集到的 poolsBonus（见上），避免二次整表扫描。
  local bonus=poolsBonus
  local available={};for i=1,#out do available[i]=i end
  -- Each premium item independently has a 10% chance (formerly 5% for essence).
  -- Use distinct slots so one premium roll never overwrites the other.
  for _,pick in ipairs(bonus)do if #available>0 then
    shop.seed=shop.seed*48271%2147483647
    if shop.seed%100<BONUS.chancePercent then
      shop.seed=shop.seed*48271%2147483647
      local at=shop.seed%#available+1;local slot=table.remove(available,at)
      out[slot]={ID=pick,Sold=0,Pos=slot-1}
    end
  end end
  assert(#out>0,'商店商品池为空');shop.Items=out;shop.generation=shop.generation+1
  if id==card_cs_pb.EXSHOP_ARM or id==card_cs_pb.EXSHOP_HAVOC then shop.cardShelfVersion=CardShop.version end
end
function S.ensure(O,id)
  if RuneShop.isShop(id)then return RuneShop.ensure(O)end
  if id==card_cs_pb.EXSHOP_DREAM then assert(O.state.role.level>=90,'梦境商店90级开放')end
  assert(supported(id),'此商店暂未恢复');if id==card_cs_pb.EXSHOP_HAVOC then require('offline/Havoc').gate(O)end;local now=math.floor(T.now(O));local day=T.day(now);local period=S.period(now,id)
  if id==card_cs_pb.EXSHOP_GUILD then require('offline/LocalGuild').ensure(O)end
  O.state.exchangeShops=O.state.exchangeShops or {};local key=tostring(id);local shop=O.state.exchangeShops[key];local changed=false
  if not shop then
    shop={version=1,ShopType=id,Items={},seed=(now+id*7919)%2147483646+1,
      generation=0,period=period,day=day,refreshes=0,at=now}
    O.state.exchangeShops[key]=shop;generate(shop,id);changed=true
  else
    assert(shop.version==1 and shop.ShopType==id and type(shop.Items)=='table'and E.uint(shop.generation)
      and E.uint(shop.seed)and E.uint(shop.day)and E.uint(shop.refreshes)and E.uint(shop.at),'商店存档无效')
    local seen={};for _,item in ipairs(shop.Items)do
      local d=card_exshop_desc[item.ID];assert(d and d.ShopType==id and not seen[item.Pos]
        and E.uint(item.Pos)and(item.Sold==0 or item.Sold==1),'商店商品记录无效');seen[item.Pos]=true
    end
    now=math.max(now,shop.at);day=T.day(now);period=S.period(now,id)
    if day>shop.day then shop.day=day;shop.refreshes=0;changed=true end
    if period>shop.period then shop.period=period;generate(shop,id);changed=true end
    if now>shop.at then shop.at=now end
  end
  if (id==card_cs_pb.EXSHOP_ARM or id==card_cs_pb.EXSHOP_HAVOC) and shop.cardShelfVersion~=CardShop.version then
    -- Rebuild obsolete slots while preserving each position's sold flag.
    local old=shop.Items;local sold={};for _,item in ipairs(old)do sold[item.Pos]=item.Sold end
    generate(shop,id)
    for _,item in ipairs(shop.Items)do item.Sold=sold[item.Pos]or 0 end
    shop.cardShelfVersion=CardShop.version;changed=true
  end
  if id==card_cs_pb.EXSHOP_ACT then
    local J=require('offline/Jinbao')
    local migrate=shop.jinbaoVersion~=J.version or #shop.Items~=#J.ids
    if not migrate then
      for i,key in ipairs(J.ids)do if shop.Items[i].ID~=key then migrate=true end end
    end
    if migrate then
      local sold={};for _,item in ipairs(shop.Items)do sold[item.ID]=item.Sold end
      shop.Items={}
      for i,key in ipairs(J.ids)do shop.Items[i]={ID=key,Pos=i-1,Sold=sold[key]or 0}end
      shop.jinbaoVersion=J.version;shop.generation=shop.generation+1;changed=true
    end
  end
  return shop,changed
end
function S.info(shop)
  if RuneShop.isShop(shop.ShopType)or shop.ShopType==card_cs_pb.EXSHOP_GUILD then return {ShopType=shop.ShopType,Items=shop.Items,ExpiredTime=RuneShop.expiry(shop)}end
  if shop.ShopType==card_cs_pb.EXSHOP_HAVOC then
    local nextPeriod=shop.period+1;local day=math.floor(nextPeriod/4);local slot=nextPeriod%4+1
    return {ShopType=shop.ShopType,Items=shop.Items,ExpiredTime=day*86400+require('offline/HavocRules').shopRefreshHours[slot]*3600-28800}
  end
  return {ShopType=shop.ShopType,Items=shop.Items,ExpiredTime=(shop.period+1)*86400+S.rules.refreshHour*3600-28800}
end
function S.limit(O)return 2147483647 end
-- Authorized policy: 神秘商店每日刷新不限次数（后端资格与客户端显示共用此开关）。
function S.unlimitedArm()return S.rules.armRefreshUnlimited end
function S.counter(O)
  local shop=O.state.exchangeShops and O.state.exchangeShops[tostring(card_cs_pb.EXSHOP_ARM)]
  local n=shop and shop.day>=T.day(T.now(O))and shop.refreshes or 0
  return {ID=card_cs_pb.COUNTER_EXSHOP_ARM_REFRESH,val=n,max=S.limit(O)}
end
-- Free "swap a round" (换一轮): only THIS shop, no money/points cost, does not consume
-- the paid refresh count, does NOT advance the natural period/day (so natural expiry
-- still fires), and grants no reward. Reuses the original pool/selection/stock and the
-- shop's monotonic `generation` as the round identity. Client UI calls it in-process
-- and renders the returned info; caller owns the transaction/save boundary.
function S.freeRefresh(O,id)
  assert(id~=card_cs_pb.EXSHOP_GUILD,'帮派商店刷新需要50钻石')
  assert(not RuneShop.isShop(id),'符文商店每天04:00刷新，不支持手动刷新')
  assert(supported(id),'此商店暂未恢复')
  local shop=S.ensure(O,id)
  local before=shop.generation
  generate(shop,id)
  assert(shop.generation==before+1,'商店换一轮未推进唯一轮次身份')
  return S.info(shop)
end
function S.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.exshop
  assert(q.cmd==p.EXSHOP_GET or q.cmd==p.EXSHOP_EXCHG or q.cmd==p.EXSHOP_REFRESH,'商店请求无效')
  local r=q.cmd==p.EXSHOP_GET and q.get or(q.cmd==p.EXSHOP_EXCHG and q.exchg or q.refresh)
  local camp=RuneShop.isShop(r.ShopType)
  -- v83: 符文商店开放手动刷新（50 钻石补货，每日上限 9999），见下方专用分支。
  -- 注意：freeRefresh（不花钱/不占次数的那条路）仍然拒绝符文商店，避免绕过付费刷新。
  if q.cmd==p.EXSHOP_GET then
    local shop,changed=S.ensure(O,r.ShopType)
    if camp then
      local msg=RuneShop.mark(O.response(p.EXSHOP,'exshop',{cmd=q.cmd,info=S.info(shop)}),shop)
      if changed then O.save()end;O.emit(msg);return
    end
    local msg=O.response(p.EXSHOP,'exshop',{cmd=q.cmd,info=S.info(shop)})
    local counter=O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters={item={S.counter(O),S.skyCounter(O)}}})
    if changed then O.save()end;O.emit(counter);O.emit(msg);return
  end
  -- v83: 符文商店手动刷新走独立分支：补货 + 回一条**带报价绑定**的 info，
  -- 让客户端照常重建货架（REFRESH 自身的回包按报价规则会被客户端忽略，属预期）。
  if camp and q.cmd==p.EXSHOP_REFRESH then
   E.run(O,req,function(bound)
    local shop=S.ensure(O,r.ShopType)
    assert(bound.shopGeneration and bound.shopGeneration==shop.generation,'商店已刷新，请重新查询商品后操作')
    RuneShop.manualRefresh(O)
    local info=S.info(shop)
    local out={RuneShop.mark(O.response(p.EXSHOP,'exshop',{cmd=p.EXSHOP_GET,info=info}),shop)}
    return {type=p.EXSHOP,field='exshop',payload={cmd=q.cmd,info=info},messages=out,event={}}
   end,nil)
   return
  end
  E.run(O,req,function(bound)
    local shop=S.ensure(O,r.ShopType)
    assert(bound.shopGeneration and bound.shopGeneration==shop.generation,'商店已刷新，请重新查询商品后操作')
    local payload={cmd=q.cmd}
    if q.cmd==p.EXSHOP_EXCHG then
      assert(E.uint(r.Pos),'商品位置无效');local item=shop.Items[r.Pos+1]
      assert(item and item.Pos==r.Pos and item.ID==r.ID,'商品已变更或位置无效')
      assert(item.Sold==0,'商品已售罄');assert(not r:HasField('Count')or r.Count==1,'该商店原入口每个格子只购买一份')
      local d=assert(RuneShop.config(item.ID));assert(d.ShopType==shop.ShopType,'商品不属于此商店')
      assert(E.uint(d.Currency)and E.uint(d.Num)and d.Num>0,'商品价格或数量无效')
      -- v73: 神秘商店允许两种币种——原有「神秘商店币」以及专属栏位的「金币」。
      if shop.ShopType==p.EXSHOP_GUILD then
        assert(d.CurrencyType==p.CURRENCY_GUILDCONT,'帮派商店币种配置不符');require('offline/LocalGuild').spendContribution(O,d.Currency)
      elseif camp then
        assert(d.CurrencyType==p.CURRENCY_TB,'符文商店支付配置无效');E.money(O.state,'tb',-d.Currency)
      elseif shop.ShopType==p.EXSHOP_ARM then
        if d.CurrencyType==p.CURRENCY_BY then E.money(O.state,'by',-d.Currency)
        else assert(d.CurrencyType==p.CURRENCY_TB,'神秘商店币种配置不符');E.money(O.state,'tb',-d.Currency)end
      elseif shop.ShopType==p.EXSHOP_ACT then assert(d.CurrencyType==p.CURRENCY_TB,'进宝商品币种配置不符');E.money(O.state,'tb',-d.Currency)
      elseif shop.ShopType==p.EXSHOP_HAVOC then assert(d.CurrencyType==p.CURRENCY_HAVOCPOINT,'天宫商店币种配置不符');E.point(O.state,p.POINTS_HAVOC,-d.Currency)
      elseif shop.ShopType==p.EXSHOP_LADDER then assert(d.CurrencyType==p.CURRENCY_LADDERPOINT,'竞技场商店币种配置不符');E.point(O.state,p.POINTS_PVP,-d.Currency)
      elseif shop.ShopType==p.EXSHOP_DREAM then assert(d.CurrencyType==p.CURRENCY_DREAMPOINT,'梦境商店币种配置不符');E.point(O.state,p.POINTS_DREAM_DUJIE,-d.Currency)
      else assert(d.CurrencyType==p.CURRENCY_ACTIVEPOINT,'佛法商店币种配置不符');E.point(O.state,p.POINTS_ACTIVE,-d.Currency)end
      if d.ItemType==1 then E.card(O,d.ItemResID,d.Num)
      elseif d.ItemType==2 then E.score(O.state,d.ItemResID,d.Num)
      elseif d.ItemType==5 and d.ItemResID==0 then require('offline/RoleProgression').add(O.state.role,d.Num,O.state)
      elseif shop.ShopType==p.EXSHOP_GUILD and d.ItemType==6 and d.ItemResID==0 then
        assert(E.uint(O.state.role.ap+d.Num),'体力超出范围');O.state.role.ap=O.state.role.ap+d.Num
      else error('此商品的原资源类型尚未支持')end
      item.Sold=1;payload.exchg={ShopType=shop.ShopType,item=item}
    else
      if shop.ShopType==p.EXSHOP_GUILD or shop.ShopType==p.EXSHOP_LADDER then E.money(O.state,'tb',-50)
      elseif shop.ShopType==p.EXSHOP_ARM then
        -- 不限次数：后端不再按当日 VIP 上限拒绝；已刷新次数 shop.refreshes 继续作为真实统计。
        if not S.unlimitedArm() then
          assert(shop.refreshes<S.limit(O),'神秘商店今日刷新次数已达VIP上限')
        end
        E.money(O.state,'tb',-S.rules.equipRefreshPrices[math.min(shop.refreshes+1,#S.rules.equipRefreshPrices)])
      elseif shop.ShopType==p.EXSHOP_HAVOC then
        -- No daily refresh limit; keep the real counter.
        E.money(O.state,'tb',-require('offline/HavocRules').shopRefreshCost)
      elseif shop.ShopType==p.EXSHOP_ACT then E.money(O.state,'tb',-50)
      elseif shop.ShopType==p.EXSHOP_DREAM then E.money(O.state,'by',-p.DREAM_SHOP_REFRESH_COST_BY)
      else E.point(O.state,p.POINTS_ACTIVE,-S.rules.fofaRefresh)end
      shop.refreshes=shop.refreshes+1;assert(E.uint(shop.refreshes),'刷新次数超出协议范围')
      generate(shop,shop.ShopType);payload.info=S.info(shop)
    end
    return {type=p.EXSHOP,field='exshop',payload=payload,
      event=shop.ShopType==p.EXSHOP_HAVOC and q.cmd==p.EXSHOP_EXCHG and {kind='havocShop',count=1}or nil,messages=camp and {}or{
      O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters={item={S.counter(O),S.skyCounter(O)}}})}}
  end,camp and RuneShop.scope(req)or nil)
end
function S.refreshExisting(O)
  local out={};local changed=false;local now=T.now(O)
  for _,id in ipairs({card_cs_pb.EXSHOP_ARM,card_cs_pb.EXSHOP_FOFABOOK,card_cs_pb.EXSHOP_HAVOC,card_cs_pb.EXSHOP_GUILD,card_cs_pb.EXSHOP_LADDER,card_cs_pb.EXSHOP_ACT,card_cs_pb.EXSHOP_DREAM})do
    local shop=O.state.exchangeShops and O.state.exchangeShops[tostring(id)]
    if shop and(T.day(now)>shop.day or S.period(now,id)>shop.period)then
      shop=S.ensure(O,id);changed=true
      out[#out+1]=O.response(card_cs_pb.EXSHOP,'exshop',{cmd=card_cs_pb.EXSHOP_GET,info=S.info(shop)})
    end
  end
  if changed then out[#out+1]=O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.UPDATE_COUNTER,counters={item={S.counter(O),S.skyCounter(O)}}})end
  local camp=O.state.exchangeShops and O.state.exchangeShops[tostring(card_cs_pb.EXSHOP_CAMPFIGHT)]
  if camp and (RuneShop.period(now)>camp.period or camp.runeShopVersion==nil)then
    local shop,dirty=RuneShop.ensure(O)
    if dirty then changed=true;out[#out+1]=RuneShop.mark(O.response(card_cs_pb.EXSHOP,'exshop',{cmd=card_cs_pb.EXSHOP_GET,info=S.info(shop)}),shop)end
  end
  return changed,out
end
function S.clientQuote(name)
  local id=ExchangeShopModel:getIShopType(name);if not supported(id)then return true end
  local O=Offline;local shop=O.state.exchangeShops and O.state.exchangeShops[tostring(id)]
  -- 符文货架只在 04:00 换期；午夜后的日期变化不代表报价过期。
  if shop and (RuneShop.isShop(id) or T.day(T.now(O))<=shop.day)
    and S.period(T.now(O),id)<=shop.period then return true end
  local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.EXSHOP
  O.fill(q.msg2s.exshop,{cmd=card_cs_pb.EXSHOP_GET,get={ShopType=id}})
  O.send(q)
  if not O.lastError and messagebox then messagebox:create1('商店','商品或刷新报价已更新，请再次点击。')end
  return false
end
function S.acceptClient(msg)
  if msg.eno~=0 then return true end
  local q=msg.msg2c.exshop;local info=q.cmd==card_cs_pb.EXSHOP_EXCHG and q.exchg or q.info
  if not supported(info.ShopType)then return true end
  local shop=Offline.state.exchangeShops and Offline.state.exchangeShops[tostring(info.ShopType)]
  if not shop then return false end
  if RuneShop.isShop(info.ShopType)and q.cmd~=card_cs_pb.EXSHOP_EXCHG and not RuneShop.acceptInfo(info,shop)then return false end
  if q.cmd==card_cs_pb.EXSHOP_EXCHG then
    local item=shop.Items[info.item.Pos+1]
    return item and item.ID==info.item.ID and item.Sold==info.item.Sold
  end
  if #info.Items~=#shop.Items then return false end
  for i,item in ipairs(info.Items)do local now=shop.Items[i]
    if now.ID~=item.ID or now.Pos~=item.Pos or now.Sold~=item.Sold then return false end
  end
  return true
end
function S.clientSkyRefresh()
  if not S.clientQuote(ExchangeShopType.sky)then return false end
  local c=S.skyCounter(Offline)
  -- No daily refresh limit.
  ExchangeShopModel:refresh(ExchangeShopType.sky);return not Offline.lastError
end
return S
