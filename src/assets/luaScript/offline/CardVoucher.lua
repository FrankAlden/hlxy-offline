-- One original conversion ticket for one original CanConvert purple hero.
local V={};local E=require('offline/FeatureEconomy')
local function valid(h)
 if not h or h.Type~=1 or h.Star~=5 or h.MaxLevel<=0 or h.AvatarID==0 then return false end
 local family=math.floor(h.ID/1000000)
 if family<21 or family>25 or h.Type<1 or h.Type>5 then return false end
 if(h.Type==1 or h.Type==2)and(h.InitHP<=1 or h.InitAtk<=1)then return false end
 return true
end
-- One lowest purple form per real character/material; no +1/+2/full-stage entries.
local roots,source
local function pool()
 if roots and source==card_hero_desc then return roots end
 local choices={};roots={};source=card_hero_desc
 for id,h in pairs(card_hero_desc)do if valid(h)then
  local key=math.floor(id/1000000)..':'..h.Type..':'..(id%1000)
  local old=choices[key]
  if not old or id<old then choices[key]=id end
 end end
 for _,id in pairs(choices)do roots[id]=true end
 return roots
end
function V.allowed(h)return valid(h)and pool()[h.ID]==true end
function V.install()
 for _,h in pairs(card_hero_desc)do h.CanConvert=V.allowed(h)and 1 or 0 end
end

function V.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.change
 assert(q.cmd==p.CONVERT,'此入口仅支持卡牌兑换券兑换')
 E.run(O,req,function()
  local id=q.targetID;local h=card_hero_desc[id]
  assert(E.uint(id)and V.allowed(h),'兑换券仅能兑换主角紫卡的初级形态')
  assert(require('offline/GuanyinForms').card(id)==id,'兑换目标形态已变更，请重新选择')
  E.score(O.state,p.FRACTION_CONVERT_ID,-1)
  E.card(O,id,1)
  local card=O.state.cards[#O.state.cards]
  require('offline/MainCardProtection').set(O.state,card.instID,false)
  return{type=p.CHANGE,field='change',payload={cmd=p.CONVERT,targetID=card.resID}}
 end)
end
return V
