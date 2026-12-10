-- Original EXSHOP_GUILDFIGHT fixed exchange shelf. No added product rows.
local S={version=1};local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
require('restable/card_exshop_desc')
function S.items()
  -- Only the two cultivation supplies are in this release's scope; do not
  -- silently expose unrelated equipment / high-value currency exchanges.
  local p=card_cs_pb;local ids={};for id,d in pairs(card_exshop_desc)do
    local needed=(d.ItemType==4 and d.ItemResID==p.POINTS_NIMBUS)or(d.ItemType==2 and d.ItemResID==p.TRUMP_COMM_MAGIC_ID)
    if d.ShopType==p.EXSHOP_GUILDFIGHT and needed then ids[#ids+1]=id end
  end
  table.sort(ids);local out={};for i,id in ipairs(ids)do out[i]={ID=id,Pos=i-1,Sold=0}end;return out
end
function S.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.exshop
  assert(O.state.role.level>=60,'法宝材料商店在玩家60级开放')
  -- Both original GoToLogic and AbilityLayer gate this store on HAVOC's
  -- confirmed max_map_id, not player level or accumulated tower merit.
  local havoc=O.state.havoc
  assert(type(havoc)=='table'and E.uint(havoc.max_map_id)and havoc.max_map_id>2,
    '原功勋商店还要求通关大闹天宫·通天路；本机缺少已通关记录。该玩法对手由服务器匹配，原包没有完整对手数据，本版不伪造解锁。普通千层塔仍可领取专属精华并分解兑换混沌精华。')
  if q.cmd==p.EXSHOP_GET then
    O.emit(O.response(p.EXSHOP,'exshop',{cmd=q.cmd,info={ShopType=p.EXSHOP_GUILDFIGHT,Items=S.items(),ExpiredTime=0}}));return
  end
  assert(q.cmd==p.EXSHOP_EXCHG,'原功勋兑换商店没有手动刷新入口')
  E.run(O,req,function()
    local r=q.exchg;local items=S.items();local item=items[r.Pos+1]
    assert(E.uint(r.Pos)and item and item.ID==r.ID,'功勋商品ID或位置无效')
    local d=assert(card_exshop_desc[r.ID]);local n=r:HasField('Count')and r.Count or 1;E.count(n)
    assert(d.ShopType==p.EXSHOP_GUILDFIGHT and d.CurrencyType==p.CURRENCY_GUILDFIGHT,'商品账户配置错误')
    E.point(O.state,p.POINTS_GUILDFIGHT,-d.Currency*n)
    if d.ItemType==2 then E.score(O.state,d.ItemResID,d.Num*n)
    elseif d.ItemType==4 and d.ItemResID==p.POINTS_NIMBUS then E.point(O.state,p.POINTS_NIMBUS,d.Num*n)
    else error('功勋商品资源类型未确认')end
    O.state.trumpSupply=O.state.trumpSupply or {version=S.version,purchases={}}
    assert(O.state.trumpSupply.version==S.version and type(O.state.trumpSupply.purchases)=='table','功勋兑换记录无效')
    local v=(O.state.trumpSupply.purchases[tostring(r.ID)]or 0)+n;assert(E.uint(v),'功勋兑换计数超限')
    O.state.trumpSupply.purchases[tostring(r.ID)]=v
    return {type=p.EXSHOP,field='exshop',payload={cmd=q.cmd,exchg={ShopType=p.EXSHOP_GUILDFIGHT,item=item}}}
  end)
end
return S
