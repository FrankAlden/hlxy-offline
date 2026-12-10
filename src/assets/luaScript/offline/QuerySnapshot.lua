-- Audited read-only handlers can update clock/task/shop ledgers, but never
-- mutate inventory, runes or a saved battle. Unknown/mutating requests use
-- the full rollback image, as before.
local Q={}
local shared={cards=true,warehouse=true,rune=true,fight=true}
function Q.capture(s)
 if not s then return nil end
 local out={};local clone=require('offline/Tasks').clone
 for k,v in pairs(s)do out[k]=shared[k]and v or(type(v)=='table'and clone(v)or v)end
 return out
end
function Q.handles(req)
 local p=card_cs_pb;local q=req.msg2s;local t=q.type
 if t==p.HEART_BEAT or t==p.CHECKNET or t==p.MISSION_INFO or t==p.FIGHT_BUDDY_LIST then return true end
 if t==p.EXSHOP then return q.exshop.cmd==p.EXSHOP_GET and q.exshop.get.ShopType~=p.EXSHOP_GUILDFIGHT end
 if t==p.MISC then
  local c=q.cardMisc.cmd
  return c==p.QUERY_PURPLE_MISSION or c==p.TASK or c==p.TASK_PROGRESS or c==p.PAY_STATUS or c==p.CLICK_BANNER
 end
 return false
end
function Q.validate(before,after)
 for k in pairs(shared)do assert(before[k]==after[k],'只读查询改动了'..k..'容器')end
end
return Q
