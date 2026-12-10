-- Independent, configuration-derived maximum bot account. Never mutate the player save.
local M={version=1};local cached
local function build(O)
 local s={role={gid={high=1,low=1},maxCardInstID=0},cards={},team={},warehouse={},scores={},seed=1234567}
 local preset=require('offline/MaxPreset');require('restable/card_level_desc')
 s.role.level=preset.roleLevel;s.role.leaderShip=assert(card_level_desc[preset.roleLevel]).Leadership
 local characters=preset.roster(O,s)
 -- Add the highest configured form of every ordinary hero family as well.
 local best={}
 for id,h in pairs(card_hero_desc)do local ch=id%1000
  if h.Type==2 and h.AvatarID~=0 and h.MaxLevel>1 and ch~=901 and ch~=902 and ch~=903 and not characters[ch]then
   local old=best[ch]and card_hero_desc[best[ch]]
   if not old or h.Star>old.Star or (h.Star==old.Star and (h.StrenLevel>old.StrenLevel or (h.StrenLevel==old.StrenLevel and h.MaxLevel>old.MaxLevel)))then best[ch]=id end
  end
 end
 local keys={};for ch in pairs(best)do keys[#keys+1]=ch end;table.sort(keys)
 for _,ch in ipairs(keys)do local id=best[ch];local h=card_hero_desc[id]
  local c=O.card(id,h.MaxLevel,require('offline/CardInstances').allocate(s))
  c.hp=math.floor(h.InitHP+h.MaxLevel*h.HPGrow/1000);c.atk=math.floor(h.InitAtk+h.MaxLevel*h.AtkGrow/1000)
  c.ultiSkillLv=math.max(1,h.MaxUltiSkillLevel or 1);require('offline/RequestedPlayerSetup').card(c)
  s.cards[#s.cards+1]=c
 end
 preset.training(s,characters)
 -- Preset supplies normal wash caps; one Pan Gu refresh adds exactly one cap.
 local names={'hp','atk','finalHurt','finalHurtReduce'}
 local caps={card_cs_pb.RUNE_LEARN_HP_MAX,card_cs_pb.RUNE_LEARN_ATK_MAX,card_cs_pb.RUNE_LEARN_HURT_MAX,card_cs_pb.RUNE_LEARN_HURT_REDUCE_MAX}
 local C=require('offline/RuneCatalog')
 for _,owner in ipairs(s.rune.characterList)do
  local slots={};for _,v in ipairs(owner.list)do slots[#slots+1]=v end
  if owner.spec then slots[#slots+1]=owner.spec end
  for _,v in ipairs(slots)do local d=C.get(v.resID)
   if d.CanLearn==1 and d.Stage>=3 then
    for _,kind in ipairs({d.LearnAttrA,d.LearnAttrB})do
     assert(names[kind] and caps[kind] and v[names[kind]]==caps[kind],'人机符文普通洗练未达上限')
     v[names[kind]]=v[names[kind]]+caps[kind]
    end
   end
  end
 end
 require('offline/RuneIndex').invalidate(s);require('offline/RuneEquipment').validate(s)
 require('offline/Assemble').refresh(s)
 return s
end
function M.state(O)
 if not cached then cached=build(O)end
 return cached
end
function M.reset()cached=nil end
return M
