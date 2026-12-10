-- Shared pure aura policy. No account writes, timers, network, or global result cache.
local P={version=95};local R=require('offline/PowerFieldRules')
local function uint(x)return type(x)=='number'and x>=0 and x%1==0 and x<=4294967295 end
local function tables()require('restable/card_leader_skill_desc')end
local function copySlots(t)local out={};if type(t)=='table'then for i=1,R.slots do out[i]=t[i]end end;return out end
local function slotsValid(t)
 if type(t)~='table'then return false end
 local count=0;for k in pairs(t)do if not uint(k)or k<1 or k>R.slots then return false end;count=count+1 end
 for i=1,count do if t[i]==nil then return false end end
 return true
end
function P.cardView(c)
 tables();local v={leaderSkillID=c.leaderSkillID or 0,skillList=copySlots(c.skillList or {}),activeSkillPos=c.activeSkillPos or 0}
 local h=card_hero_desc[c.resID]
 -- Proven old O.card initialization: raw hero default, never a guessed past draw.
 -- Return a view only. The exact saved fields remain unchanged until an explicit edit.
 if #v.skillList==0 and v.leaderSkillID~=0 and h and h.LeaderSkillID==v.leaderSkillID and card_leader_skill_desc[v.leaderSkillID]then
  v.skillList={v.leaderSkillID};v.activeSkillPos=0;v.legacyDefault=true
 end
 -- Old saves may retain a selected non-default aura without learned slots.
 -- Preserve that server-owned selection for combat/display; do NOT invent a
 -- learned slot or count it toward another captain's learned-aura synergy.
 local selected=card_leader_skill_desc[v.leaderSkillID]
 v.legacySelected=#v.skillList==0 and v.leaderSkillID~=0 and selected~=nil
   and v.activeSkillPos==0 and h~=nil and not v.legacyDefault
 local valid=slotsValid(c.skillList or {}) and #v.skillList<=R.slots and uint(v.activeSkillPos)and v.activeSkillPos<R.slots
 for _,id in ipairs(v.skillList)do valid=valid and uint(id)and(id==0 or card_leader_skill_desc[id]~=nil)end
 v.consistent=valid and(v.leaderSkillID==0 or v.legacySelected or v.skillList[v.activeSkillPos+1]==v.leaderSkillID)
 if not v.consistent and valid and selected and v.leaderSkillID~=0 then
  for index,id in ipairs(v.skillList)do
   if id==v.leaderSkillID then v.activeSkillPos=index-1;v.consistent=true;v.legacyPointer=true;break end
  end
 end
 return v
end
function P.matches(v,id)
 if not v.consistent or id==0 then return false end
 for _,n in ipairs(v.skillList)do if n==id then return true end end
 return false
end
function P.uiMatches(c,id)
 if not c then return false end
 return P.matches(P.cardView({resID=c.m_iResID,leaderSkillID=c.m_iStudyLeaderSkillID,
   skillList=c.m_iSkillList,activeSkillPos=c.m_iLeaderSkillPos or 0}),id)
end
function P.tier(n)return math.min(n,4)end
function P.percent(d,n)return assert(d.Gains[P.tier(n)+1])*100/(d.GainDivisor or R.gainDivisor)end
return P
