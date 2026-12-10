-- Resolve combat loot to real golden player cards; never grant enemy templates.
local G={};local cache={};local fallback
function G.enemyTemplate(id)
 local h=card_hero_desc[id]
 return h and (h.Type==1 or h.Type==2) and (math.floor(id/1000000)==26 or h.InitHP<=1 and h.InitAtk<=1) or false
end
local function player(id,h)
 local family=math.floor(id/1000000)
 return (family==21 or family==22) and (h.Type==1 or h.Type==2) and h.InitHP>1 and h.InitAtk>1
end
function G.card(id)
 id=require('offline/GuanyinForms').card(id)
 local h=assert(card_hero_desc[id],'掉落卡牌配置不存在')
 if h.Type~=1 and h.Type~=2 then return id end
 local enemy=G.enemyTemplate(id)
 if not enemy and h.HasGoldenBox==1 then return id end
 if cache[id]then return cache[id]end
 local best,rank
 for target,d in pairs(card_hero_desc)do
  local sameName=d.Name==h.Name and h.Name~=''
  local sameAvatar=d.AvatarID==h.AvatarID
  local sameFamily=target%1000==id%1000
  if player(target,d) and d.HasGoldenBox==1 and d.MaxLevel>1 and d.AvatarID~=0
   and (sameName or sameAvatar or not enemy and sameFamily and d.Type==h.Type) then
   local value=(sameName and 0 or sameAvatar and 1000 or 2000)+math.abs(d.Star-h.Star)*100+(d.Star<h.Star and 50 or 0)+(d.StrenLevel or 0)
   if not rank or value<rank or value==rank and target<best then best=target;rank=value end
  end
 end
 if not best then
  if not fallback then
   fallback={}
   for _,candidate in ipairs(require('offline/HavocExtraIndex').pools.goldBorder)do
    local d=card_hero_desc[candidate]
    if d and d.HasGoldenBox==1 and player(candidate,d)then fallback[#fallback+1]=candidate end
   end
  end
  assert(#fallback>0,'金边掉落候选为空');best=fallback[id%#fallback+1]
 end
 best=require('offline/GuanyinForms').card(best)
 assert(card_hero_desc[best].HasGoldenBox==1 and player(best,card_hero_desc[best]),'掉落目标不是正常金边卡: '..id..' -> '..best)
 cache[id]=best;return best
end
function G.repair(state)
 local changed=false
 for _,where in ipairs({'cards','warehouse'})do for _,c in ipairs(state[where]or {})do
  if G.enemyTemplate(c.resID)then
   local id=G.card(c.resID);local h=card_hero_desc[id]
   local seen={}
   while c.level>h.MaxLevel and h.NextID~=0 and not seen[id]do
    seen[id]=true;local nextHero=card_hero_desc[h.NextID]
    if not nextHero or nextHero.HasGoldenBox~=1 or not player(h.NextID,nextHero)then break end
    id=h.NextID;h=nextHero
   end
   if c.level>h.MaxLevel then
    local replacement,rank
    local old=card_hero_desc[c.resID]
    for candidate,d in pairs(card_hero_desc)do
     if player(candidate,d)and d.HasGoldenBox==1 and d.MaxLevel>=c.level then
      local value=(d.Name==old.Name and 0 or d.AvatarID==old.AvatarID and 1000 or 2000)+math.abs(d.Star-old.Star)*100+(d.StrenLevel or 0)
      if not rank or value<rank or value==rank and candidate<replacement then replacement=candidate;rank=value end
     end
    end
    assert(replacement,'没有能够保留此卡等级的正常金边形态')
    id=replacement;h=card_hero_desc[id]
   end
   c.resID=id
   c.hp=math.floor(h.InitHP+(c.level-1)*h.HPGrow/10000)
   c.atk=math.floor(h.InitAtk+(c.level-1)*h.AtkGrow/10000)
   c.leaderSkillID=h.LeaderSkillID or 0;changed=true
  end
 end end
 return changed
end
return G
