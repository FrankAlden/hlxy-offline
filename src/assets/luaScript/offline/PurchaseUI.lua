local U={}
local P=require('offline/Purchases')
local products={};local catalog=require('offline/PurchaseCatalog');local indices={}
for index in pairs(catalog)do indices[#indices+1]=index end;table.sort(indices)
for _,index in ipairs(indices)do products[#products+1]=catalog[index]end
function U.display(item)
 if not item then return end
 local O=require('offline/Offline');if not O.state then O.init()end;local grant,credit,first=P.quote(O.state,item.payIndex)
 local row={};for k,v in pairs(item)do row[k]=v end
 row.ItemName=string.format('本次到账 %.0f 钻石',grant);row.grant=grant;row.credit=credit;row.first=first
 row.detail=string.format('基础%.0f＋首购赠送%.0f',item.Diamond,grant-item.Diamond)
 return row
end

function U.begin(id)
  if U.pending then return false end
  -- The request boundary refreshes timers and ledgers before committing.
  -- Quoting a product needs only the loaded role and purchase ledger.
  local O=require('offline/Offline');if not O.state then O.init()end
  local grant,credit,first=P.quote(O.state,id)
  local serial=O.state.purchases.lastSerial+1
  local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.MARKET
  O.fill(q.msg2s.market,{cmd=card_cs_pb.CARD_MARKET_RECHARGE,reCharge={
    Sessionid='offline-purchase-v1',Sessiontype='',Openkey='',Pf='',Pfkey='',
    Zoneid='',loginSrc='',ver=serial,payID=id}})
  U.pending={id=id,serial=serial,request=q,grant=grant,credit=credit,first=first}
  local sent=NetEngine:SendMsgToSvr(q)
  if not sent or O.lastError then U.pending=nil;return false end
  return true
end

function U.installBusiness(B)
  B.GetPayCount=function()return #products end
  B.GetPayRes=function(self,index)return U.display(products[index+1])end
  B.GetPayResByPayIndex=function(self,id)for _,item in ipairs(products)do if item.payIndex==id then return U.display(item)end end end
  B.ReqPay=U.begin
  B.SendMarketRecharge=function(self,id)
    -- An old payment/reconnect callback must never create a new free purchase.
    if U.pending and U.pending.id==id then
      return NetEngine:SendMsgToSvr(U.pending.request)
    end
    return false
  end
  B.MarkBuyRecord=function()end
  B.CheckBuyRecord=function()return U.pending~=nil end
  B.OnPaySuccess=function()end
  B.OnPayCancel=function()U.pending=nil end
  B.RegPayInfo=function()B.PayInfoItems={}end
  B.RemoveBuyRecord=function(id,force)
    if force then U.pending=nil;return end
    local item=U.pending
    if not item or item.id~=id then return end
    U.pending=nil -- A duplicated PAY_NOTIFY cannot show/award this twice.
    local ledger=Offline.state and Offline.state.purchases
    if messagebox and ledger and ledger.lastSerial==item.serial and ledger.lastPayID==id then
      messagebox:create1('免费购买成功',string.format(
        '本次到账 %.0f 钻石（基础%.0f＋首购赠送%.0f）。\n当前余额：%.0f；VIP累计增加%.0f，当前VIP %d。\n免费领取，无需付款。',
        item.grant,P.product(id).Diamond,item.grant-P.product(id).Diamond,Offline.state.role.tb,item.credit,Offline.state.role.vipLevel))
    end
  end
  B.GetPayDesc=function(index)
    local item=BusinessSystem:GetPayRes(index);if not item then return '','' end
    -- GetPayRes already computed the live first-purchase quote. Never run a
    -- full-account init again for each cell in the eight-product list.
    local grant,credit,first=item.grant,item.credit,item.first
    return first and '首购' or '',string.format(
      '<font color="0x48698B" size="22">免费获得 %d 钻石\nVIP 累计 +%d</font>',grant,credit)
  end
end

function U.installLayer(B)
  local init=B.PayListCellInit
  B.PayListCellInit=function(index,cell)
    local ui=ccb['PayList'..index]
    if ui and ui.lblItemDesc then ui.lblItemDesc:removeAllChildrenWithCleanup(true)end
    init(index,cell)
    ui=ccb['PayList'..index];local item=BusinessSystem:GetPayRes(index)
    if ui and item and ui.lblOther then ui.lblOther:setString(item.detail);ui.lblOther:setVisible(true)end
    if ui and ui.lblCost then ui.lblCost:setString('免费购买')end
  end
  local event=B.PayListCellEvent
  B.PayListCellEvent=function(fn,tableview,cell,touch)
    if fn=='cellTouched' then
      if not cell then return end
      local item=BusinessSystem:GetPayRes(cell:getIdx())
      if item then return U.begin(item.payIndex)end
      return
    end
    return event(fn,tableview,cell,touch)
  end
  local update=B.UpdateVIPGrowupBar
  B.UpdateVIPGrowupBar=function()
    update()
    local r=CardRole.roleData;local nextVip=card_vip_desc[r.vipLevel+1]
    local ui=ccb.vipgrowupbar
    if nextVip then
      ui.vipdesc:setString(string.format('再免费购买 %d 基础钻石，升至 VIP %d',
        math.max(0,nextVip.Tb-r.accuTb),r.vipLevel+1))
    else ui.vipdesc:setString('已达到最高 VIP 等级')end
  end
end

return U
