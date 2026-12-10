-- Original type/colour tables plus the user-requested green auto-selection and
-- manual purple permission. XP/cost/level calculations stay in original logic.
local U={}
local K=require('offline/CardKinds');local A=require('offline/CardActions')
function U.colour(h)
  local c=K.colors[h.Star];return c and c.name
end
function U.manual(h)
  if not h or h.Type==K.types.Unknow or h.Type==K.types.Sliver then return false end
  if (h.Type==K.types.LeadingRole or h.Type==K.types.Hero)and h.Star>=5 then
    return U.colour(h)=='紫卡'
  end
  return true
end
function U.auto(h)
  if not U.manual(h)or U.colour(h)=='紫卡'then return false end
  return U.colour(h)=='白卡' or U.colour(h)=='绿卡' or h.Type==K.types.Monster
end
function U.clientAllowed(card,target,ctx)
  if not card or not U.manual(card.pHeroDesc)then return false end
  return A.eligible(Offline,card.m_uInstID,target,ctx)
end
function U.initList(rapid)
  rapid.showList={};local target=UpgradeSystem:GetTarget();local ctx=A.context(Offline)
  for _,entry in ipairs(CardLogic.showList)do
    local card=CardLogic:GetCard(entry.instid)
    if card and U.auto(card.pHeroDesc)and U.clientAllowed(card,target,ctx)then
      rapid.showList[#rapid.showList+1]=entry.instid
    end
  end
  local function priority(c)
    local colour=U.colour(c.pHeroDesc)
    return colour=='白卡'and 1 or colour=='绿卡'and 2 or 3
  end
  table.sort(rapid.showList,function(a,b)
    local x,y=CardLogic:GetCard(a),CardLogic:GetCard(b);local px,py=priority(x),priority(y)
    if px~=py then return px<py end
    local ex,ey=x:GetSwallowXp(),y:GetSwallowXp()
    if ex~=ey then return ex>ey end -- Original XP-descending preference within one colour.
    return a<b
  end)
end
function U.select(rapid,limit)
  rapid.consumeList={}
  local target=UpgradeSystem:GetTargetCard();if not target or target:IsFullLevel()then return end
  local need=target:GetFullUpgradeXp()-target.m_iXp;local xp=0
  for _,id in ipairs(rapid.showList)do
    if #rapid.consumeList>=limit or xp>=need then break end
    rapid.consumeList[#rapid.consumeList+1]=id
    xp=xp+CardLogic:GetCard(id):GetSwallowXp()
  end
end
return U
