-- Explicit operations that cannot write the rune ledger. Other account data
-- still gets the full detached rollback image, including cards and receipts.
local S={}
function S.sharesRune(req)
 local p=card_cs_pb;local q=req.msg2s
 if q.type==p.ENTER_FIGHT or q.type==p.UPGRADE or q.type==p.UPCLASS then return true end
 if q.type==p.MARKET then return q.market.cmd==p.CARD_MARKET_RECHARGE end
 if q.type==p.EXSHOP then
  return q.exshop.cmd==p.EXSHOP_EXCHG and q.exshop.exchg.ShopType==p.EXSHOP_HAVOC
 end
 return false
end
return S
