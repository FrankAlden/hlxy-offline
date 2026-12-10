local TrustWork=require('offline/TrustWork')
-- Account container index, never a battle snapshot. Entries retain their exact
-- container slot and identity; replacement/move/insert invalidates immediately.
-- Imported state is checked in full on first access, and every saved mutation
-- is checked before the sole disk commit. No player data is stored in this cache.
local I={};local cache=setmetatable({},{__mode='k'})
local function build(s)
 local v={cards=s.cards,warehouse=s.warehouse,n=#s.cards,w=#(s.warehouse or{}),ids={}}
 for _,name in ipairs({'cards','warehouse'})do
  for pos,c in ipairs(s[name]or{})do TrustWork.check('instance-index')
   assert(type(c.instID)=='number'and c.instID>0 and c.instID%1==0 and not v.ids[c.instID],'卡牌实例编号无效或重复')
   v.ids[c.instID]={card=c,pos=pos,where=name}
  end
 end
 cache[s]=v;return v
end
function I.validate(s)return build(s)end
function I.invalidate(s)cache[s]=nil end
function I.find(s,id,where)
 local v=cache[s]
 if not v or v.cards~=s.cards or v.warehouse~=s.warehouse or v.n~=#s.cards or v.w~=#(s.warehouse or{})then v=build(s)end
 local e=v.ids[id]
 if not e or(s[e.where]or{})[e.pos]~=e.card or e.card.instID~=id then v=build(s);e=v.ids[id]end
 if e and e.where==(where or 'cards')then return e.card end
end
return I
