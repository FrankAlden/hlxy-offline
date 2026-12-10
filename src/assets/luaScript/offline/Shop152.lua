-- Explicit local products. All screens read the same catalog as settlement.
require('restable/card_exshop_desc');require('restable/card_hero_desc')
local S={moneyCard=25600109,moneyRow=94011,panguBundle=1000}
local function clone(t)local out={};for k,v in pairs(t)do out[k]=type(v)=='table'and clone(v)or v end;return out end
assert(not card_hero_desc[S.moneyCard],'元宝卡ID冲突')
local h=clone(assert(card_hero_desc[25600108]));h.ID=S.moneyCard;h.Name='橙色元宝卡';h.Desc='出售可获得10亿金币。'
h.SellBasePrice=1000000000;h.SellPriceIndx=0;h.CanUpclass=0;h.NextID=0;h.ConsumeID=0
card_hero_desc[h.ID]=h
assert(not card_exshop_desc[S.moneyRow],'元宝商品ID冲突')
local d=clone(assert(card_exshop_desc[4010]));d.ID=S.moneyRow;d.Name=h.Name;d.Desc=h.Desc;d.ItemType=1;d.ItemResID=h.ID;d.Num=1;d.Star=6
card_exshop_desc[d.ID]=d
for _,v in pairs(card_exshop_desc)do if v.ItemResID==card_cs_pb.RUNE_BANGOOD_ID and v.ItemType==2 then
 v.Currency=v.Currency*S.panguBundle/v.Num;v.Num=S.panguBundle;v.Name='盘古印×1000';v.Desc=v.Desc..' 每次购买1000个，价格按原单价计算。'
end end
return S
