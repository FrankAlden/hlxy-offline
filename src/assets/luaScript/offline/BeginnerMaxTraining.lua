-- One-time requested full training; preserve existing instance IDs and all progress.
local U={version=1}
function U.migrate(O,s)
 if s.beginnerMaxTrainingVersion==U.version then return false end
 local T=require('offline/Tasks');local P=require('offline/MaxPreset')
 require('offline/CardInstances').migrate(s)
 local template={role=T.clone(s.role),cards={},team={},warehouse={}}
 local characters=P.roster(O,template);local by={}
 for _,c in ipairs(template.cards)do by[c.resID%1000]=c end
 local seen={};local A=require('offline/RequestedPlayerSetup');local Protect=require('offline/MainCardProtection')
 for _,list in ipairs({s.cards or{},s.warehouse or{}})do for _,c in ipairs(list)do
  local h=card_hero_desc[c.resID]
  if h and(h.Type==1 or h.Type==2)then
   local best=by[c.resID%1000]
   if h.Type==1 and best then
    seen[c.resID%1000]=true
    c.resID=best.resID;c.level=best.level;c.hp=best.hp;c.atk=best.atk;c.ultiSkillLv=best.ultiSkillLv;c.xp=0
    Protect.set(s,c.instID,true)
   else
    c.level=h.MaxLevel;c.xp=0;c.ultiSkillLv=math.max(1,h.MaxUltiSkillLevel or 1)
    c.hp=math.floor(h.InitHP+c.level*h.HPGrow/1000);c.atk=math.floor(h.InitAtk+c.level*h.AtkGrow/1000)
   end
   A.card(c)
  end
 end end
 -- Template IDs came from the current allocator high-water mark; reserve them
 -- even when a corresponding owned family makes that template unnecessary.
 s.role.maxCardInstID=math.max(s.role.maxCardInstID or 0,template.role.maxCardInstID or 0)
 for _,c in ipairs(template.cards)do if not seen[c.resID%1000]then
  A.card(c);s.cards[#s.cards+1]=c;Protect.set(s,c.instID,true)
 end end
 Protect.migrate(s)
 require('restable/card_level_desc');local lv=assert(card_level_desc[250])
 s.role.level=250;s.role.xp=0;s.role.leaderShip=lv.Leadership
 s.role.bagLimit=math.max(s.role.bagLimit or 0,lv.BagLimit);s.role.frdLimit=math.max(s.role.frdLimit or 0,lv.FrdLimit)
 s.role.tb=999999999;s.role.by=999999999;s.role.ap=999999999;s.role.nextApTimer=0
 s.scores=s.scores or{};P.training(s,characters)
 s.requestedRunePresetVersion=nil;require('offline/RequestedRunePreset').migrate(s)
 -- Grant up to five fully trained copies, but never delete excess owned cards.
 s.fiveHeroCopiesVersion=nil;require('offline/FiveHeroCopies').migrate(s)
 s.maxPreset={version=P.version,roleLevel=250}
 require('offline/Inventory').index(s);require('offline/CardIndex').invalidate(s)
 require('offline/Fofa').validate(s);require('offline/Practice').validate(s)
 require('offline/RuneEquipment').validate(s);require('offline/Jinshen').migrate(s)
 require('offline/Assemble').refresh(s)
 s.beginnerMaxTrainingVersion=U.version
 return true
end
return U
