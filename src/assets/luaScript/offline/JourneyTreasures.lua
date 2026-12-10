local M={}
local F=require('offline/Fofa')
local FofaProfiles=require('offline/FofaProfiles')
local TrumpProfiles=require('offline/TrumpProfiles')
local RuneCatalog=require('offline/RuneCatalog')
local RuneProfile=require('offline/RuneProfile')
require('restable/card_trump_desc')
require('restable/fofa_desc')

local runeId=69200036
local plusForms={
 [21400110]=21410110,[21400120]=21410120,[21400307]=21410307,
 [21400401]=21410401,[21400411]=21410411,[21400415]=21410415,
}

function M.options(run,kind)
 local list={}
 for i,card in ipairs(run.cards)do
  local h=card_hero_desc[card.resID]
  local character=card.resID%1000
  local row=card_trump_desc[character*10000+10]
  local fofa=fofa_desc[character]
  if kind=='rune' and not card.rune then
   local rune=RuneCatalog.get(runeId)
   list[#list+1]={index=i,label=h.Name,detail=rune.Desc,item=rune.Name}
  elseif h.Type==1 and row and (kind=='trump' and not card.trump
      or kind=='fofa' and not card.fofa and fofa and fofa.IsSeal==0) then
   local plus=kind=='fofa' and plusForms[card.resID] or nil
   local detail=kind=='trump' and row.SealDesc or nil
   if plus then detail='进阶为 '..card_hero_desc[plus].Name..'，第 1 回合释放必杀' end
   list[#list+1]={index=i,label=h.Name,detail=detail,item=kind=='trump' and row.Name or '佛法十四重',plus=plus}
  end
 end
 return list
end

function M.assign(run,index)
 local kind=run.treasure
 for _,option in ipairs(M.options(run,kind))do
  if option.index==index then
   local card=run.cards[index]
   card[kind]=true
   if option.plus then
    card.resID=option.plus
    card.fofaFirstRound=true
   end
   return
  end
 end
 error('该角色不能获得此奖励',0)
end

function M.apply(unit,card)
 if not card.trump and not card.fofa and not card.rune then return end
 local id=card.resID%1000
 local base=unit.base
 base.hp=unit.maxhp;base.atk=unit.atk
 local ownership=(card.trump or card.fofa) and {{id=id*10,level=10}} or {}
 local state={Trump={list=ownership},fofa={list={}}}
 local rune
 if card.rune then
  local row=RuneCatalog.get(runeId)
  rune=RuneProfile.snapshot({list={},spec={instID=base.instID,resID=runeId,level=1,attrType=row.AttrType}})
 end
 if card.fofa then state.fofa.list[1]={characterID=id,level=14,consumeBook=0} end
 if card.fofa or rune then unit.fofaEffects=FofaProfiles.snapshot(state,base,rune) end
 if not card.trump and not card.fofa then return end
 local training=F.snapshot(state,base,unit.fofaEffects)
 if card.trump then
  unit.trumpEffects=TrumpProfiles.snapshot(state,base)
 else
  local hp,atk=F.trumpBonus(state,base)
  training.hp=training.hp-hp;training.atk=training.atk-atk
  local hero=card_hero_desc[base.resID]
  if training.ulti==hero.BoundUltiSkillID
   and (F.stage(state,base.resID)<3 or not hero.FofaUltiSkillID or hero.FofaUltiSkillID<=0) then
   training.ulti=hero.UltiSkillID
  end
 end
 unit.maxhp=unit.maxhp+training.hp
 unit.hp=math.max(1,math.floor(unit.maxhp*card.hp/1000))
 unit.atk=unit.atk+training.atk
 unit.skill=training.skill
 unit.ulti=training.ulti
 if card.fofa and card.fofaFirstRound then unit.ultimateFirstRound=1 end
end

return M
