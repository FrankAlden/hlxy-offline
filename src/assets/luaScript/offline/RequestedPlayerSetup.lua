-- One-time requested attack lineup and learned-aura slots. Manual edits after
-- applying this version are preserved, not overwritten on every login.
local U={version=1,auras={13999991,13000045}}
U.teams={{302,110,120,303,400},{130,212,213,214,309},{150,215,310,312,313},{307,311,406,414,416},{140,404,412,413,415}}
function U.card(c)
 local h=card_hero_desc[c.resID]
 if h and(h.Type==1 or h.Type==2)and(h.MaxSkill or 0)>0 then
  c.leaderSkillID=U.auras[1];c.activeSkillPos=0
  c.skillList=(h.MaxSkill>=2)and{U.auras[1],U.auras[2]}or{U.auras[1]}
  return true
 end
 return false
end
function U.migrate(s)
 require('restable/card_hero_desc')
 local T=require('offline/Tasks');local changed=false
 if s.requestedHeroAuraVersion~=U.version then
  for _,list in ipairs({s.cards or{},s.warehouse or{}})do for _,c in ipairs(list)do U.card(c)end end
  s.requestedHeroAuraVersion=U.version;changed=true
 end
 if s.requestedWorldAttackVersion==U.version then return changed end
 local by={}
 for _,c in ipairs(s.cards or{})do local h=card_hero_desc[c.resID]
  if h and h.Type==1 then local key=c.resID%1000;local old=by[key]
   if not old or c.level>old.level or(c.level==old.level and c.resID>old.resID)then by[key]=c end
  end
 end
 local teams={}
 for i,characters in ipairs(U.teams)do local team={members={}}
  for pos,key in ipairs(characters)do
   local c=by[key];if not c then return changed end -- No fabricated cards on partial saves.
   team.members[pos]={instID=c.instID,arrayPos=pos};if pos==1 then team.leader=c.instID end
  end;teams[i]=team
 end
 local a=s.localWorldArena or{version=1,rating=1000,serial=0,wins=0,losses=0,reports={},teams={}}
 -- Preserve the old default defense when it previously fell back to attack.
 if not a.defTeams and #a.teams==5 then a.defTeams=T.clone(a.teams)end
 a.teams=teams;a.attackPresetVersion=1;a.attackSaved=true;a.pending=nil
 s.localWorldArena=a;s.requestedWorldAttackVersion=U.version
 return true
end
return U
