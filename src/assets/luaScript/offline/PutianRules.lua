-- Pure input projection for 普天同庆. Never mutate cards or player training.
-- Preserve raw card growth and native normal/ultimate skills; only roster bonds
-- and captain aura may add stats. Forbidden cultivation profiles are never built.
require('restable/card_hero_desc')
local R={version=1,ruleset='putian-local-v1',item=65040600,formationID=110100}
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
local function keys(t,allowed)
 assert(type(t)=='table'and getmetatable(t)==nil,'普天同庆快照无效')
 for k in pairs(t)do assert(allowed[k],'普天同庆快照含额外加成或未知字段')end
end
local cardKeys={instID=true,resID=true,level=true,hp=true,atk=true,ultiSkillLv=true,leaderSkillID=true,skillList=true,activeSkillPos=true}
local function card(c)
 local out={}
 for k in pairs(cardKeys)do out[k]=require('offline/Tasks').clone(c[k])end
 local aura=require('offline/PowerField').cardView(c)
 assert(aura.consistent,'气场记录不一致，请重新激活气场')
 out.leaderSkillID=aura.leaderSkillID;out.skillList=require('offline/Tasks').clone(aura.skillList);out.activeSkillPos=aura.activeSkillPos
 assert(card_hero_desc[out.resID]and uint(out.instID)and out.instID>1
  and uint(out.level)and out.level>0 and uint(out.hp)and out.hp>0 and uint(out.atk)
  and uint(out.ultiSkillLv)and out.ultiSkillLv>0,'普天同庆基础卡牌数据无效')
 return out
end
function R.units(snapshot,camp)
 local units={}
 for _,entry in ipairs(snapshot.formation)do
  local c,m=entry.card,entry.member;local h=assert(card_hero_desc[c.resID])
  units[#units+1]={camp=camp,pos=m.arrayPos,resid=c.resID,instID=c.instID,
   hp=c.hp,maxhp=c.hp,atk=c.atk,skill=h.NormalSkillID,ulti=h.UltiSkillID,
   base=c,skillLevel=c.ultiSkillLv,prof=h.Prof}
 end
 table.sort(units,function(a,b)return a.pos<b.pos end)
 return units
end
function R.aura(snapshot,camp)
 local cards={};for _,entry in ipairs(snapshot.formation)do cards[#cards+1]=entry.card end
 return require('offline/PowerFieldCombat').snapshot(cards,snapshot.leader,camp)
end
function R.power(snapshot)
 local units=R.units(snapshot,0)
 local bonds=require('offline/TeamGroups').calculate(units)
 local ids,views={},{}
 for _,u in ipairs(units)do
  local c,b=u.base,bonds[u.instID]
  local hp,atk=c.hp+b.hp,c.atk+b.atk
  ids[#ids+1]=c.instID
  views[c.instID]={pHeroDesc=card_hero_desc[c.resID],m_iResID=c.resID,
   m_chUltiSkillLevel=c.ultiSkillLv,m_uLevel=c.level,
   m_iStudyLeaderSkillID=c.leaderSkillID,m_iSkillList=c.skillList,GetHp=function()return hp end,GetAtk=function()return atk end}
 end
 local team={teammemberList=ids,GetLeaderCard=function()return views[snapshot.leader]end}
 -- Original aura BP term; all forbidden cultivation providers are zero.
 -- Aura HP/ATK remains a combat effect, not a second copy of its BP contribution.
 require('restable/card_bp')
 require('offline/BattlePowerFormula')(team,false,{CardLogic={GetCard=function(_,id)return views[id]end},
  CommonFunc={IsMainCard=function()return false end},TrumpLogic={GetExclusiveTrumpBp=function()return 0 end},
  PracticeLayer={getCurPracBp=function()return 0 end},JinshenLogic={getBpByJinshen=function()return 0 end},card_bp=card_bp})
 R.aura(snapshot,0) -- Validate the same captain/roster boundary used in combat.
 assert(uint(team.teambp),'普天同庆战力超出范围')
 return team.teambp
end
function R.validate(snapshot)
 keys(snapshot,{version=true,ruleset=true,formation=true,leader=true,bp=true})
 assert(snapshot.version==R.version and snapshot.ruleset==R.ruleset,'普天同庆战斗规则不匹配')
 assert(type(snapshot.formation)=='table'and #snapshot.formation>=1 and #snapshot.formation<=5,'普天同庆阵容数量无效')
 local seen,pos={},{}
 for i,entry in ipairs(snapshot.formation)do
  keys(entry,{member=true,card=true});keys(entry.card,cardKeys)
  keys(entry.member,{instID=true,arrayPos=true})
  local c,m=card(entry.card),entry.member
  assert(m.instID==c.instID and uint(m.arrayPos)and m.arrayPos>=1 and m.arrayPos<=6
   and not seen[c.instID]and not pos[m.arrayPos],'普天同庆阵容身份或站位重复')
  seen[c.instID]=true;pos[m.arrayPos]=true
 end
 for k in pairs(snapshot.formation)do assert(uint(k)and k>=1 and k<=#snapshot.formation,'普天同庆阵容索引无效')end
 assert(seen[snapshot.leader]and snapshot.bp==R.power(snapshot),'普天同庆队长或有效战力不匹配')
 return true
end
function R.snapshot(state,team)
 local snapshot={version=R.version,ruleset=R.ruleset,leader=team.leaderInstID,formation={}}
 for _,m in ipairs(team.members)do
  local c=assert(require('offline/CardIndex').find(state,m.instID,'cards'),'参战卡牌不在背包')
  snapshot.formation[#snapshot.formation+1]={member={instID=m.instID,arrayPos=m.arrayPos},card=card(c)}
 end
 table.sort(snapshot.formation,function(a,b)return a.member.arrayPos<b.member.arrayPos end)
 snapshot.bp=R.power(snapshot);R.validate(snapshot)
 return snapshot
end
return R
