-- v36: static main-team score. Battle damage never reads role.bp.
local B={version=1}
local marks=setmetatable({},{__mode='k'});local used=setmetatable({},{__mode='k'})
local function main(id)return math.floor(id/1000000)%10==1 end
local function loadTables()
 for _,n in ipairs({'card_bp','card_pvp_match_paramdesc','card_practice_desc','jinshen_lvup_desc','jinshen_spec_lvup_desc','jinshen_spec_cond_desc'})do require('restable/'..n)end
end
local function pvp(s,c)
 if s.role.level<card_cs_pb.PVP_LEVEL_MIN then return 0,0 end
 local p=s.pvpInfo or {};local score=p.group and p.group.enterRank or 0
 if score==0 then score=require('offline/FeatureEconomy').points(s,card_cs_pb.POINTS_PVP_RANK)end
 for _,d in ipairs(card_pvp_match_paramdesc)do if score>=d.RankMin and score<=d.RankMax then
  return math.floor(c.hp*d.HpGain/100),math.floor(c.atk*d.AtkGain/10000)
 end end;return 0,0
end
function B.attributes(s,c,shared)
 loadTables()
 local a=shared and shared.assemble or require('offline/Assemble').total(s)
 local p=require('offline/FofaProfiles').snapshot(s,c)
 local f=require('offline/Fofa').snapshot(s,c,p)
 local e=require('offline/Equipment').snapshot(s,c)
 local ph,pa=pvp(s,c)
 local g=(shared and shared.groups or require('offline/TrumpGroups').preview(s))[c.instID]or {hp=0,atk=0}
 local hp=c.hp+a.hp+f.hp+e.hp+ph+g.hp
 local atk=c.atk+a.atk+f.atk+e.atk+pa+g.atk
 atk=atk+require('offline/RuneProfile').attackExtra(p.rune,atk)
 -- Same v34 CardObject wrapper: rune HP occurs exactly once inside extraHp.
 hp=hp+require('offline/FofaProfiles').extraHp(p,hp)
 return hp,atk
end
function B.equipment(s,c)
 if not main(c.resID)or not card_collections_desc[(c.resID%1000)*10+1]then return 0 end
 local v=require('offline/Equipment').info(s,c.resID%1000);local total,resist=0,0
 for stage=1,v.stage do local d=card_collections_desc[v.id*10+stage]
  for pos,id in ipairs(d.Arms)do if stage<v.stage or math.floor(v.flag/2^(pos-1))%2==1 then
   local it=card_scoredesc[id];total=total+it.Bp
   if stage==v.stage and(pos==2 or pos==3)then resist=resist+120*((v.lvupList or {})[pos]or 0)end
  end end
 end
 return total+math.floor(resist/3.88)
end
local function accountExtra(s)
 local prac,js=require('offline/PracticeConfig').bp(s),0
 for _,v in ipairs(s.jinshen and s.jinshen.list or {})do
  if v.prof>=1 and v.prof<=9 and v.level>0 then js=js+assert(jinshen_lvup_desc[v.level],'金身评分等级配置缺失').Bp end
 end
 for _,v in ipairs(s.jinshen and s.jinshen.specList or {})do
  if jinshen_spec_cond_desc[v.id]and v.level>0 then js=js+assert(jinshen_spec_lvup_desc[v.level],'特殊金身评分配置缺失').Bp end
 end
 return prac,js
end
function B.calculate(s,roster,leader,baseOnly)
 loadTables();roster=roster or s.team;leader=leader or s.leader
 local byID={};for _,m in ipairs(roster or{})do byID[m.instID]=require('offline/CardIndex').find(s,m.instID)end
 local shared=not baseOnly and {assemble=require('offline/Assemble').total(s),groups=require('offline/TrumpGroups').preview(s,roster)}
 local views,ids,seen={},{},{}
 for _,m in ipairs(roster or {})do local c=byID[m.instID]
  assert(c and not seen[c.instID],'主队战力：卡牌实例不存在或重复');seen[c.instID]=true;ids[#ids+1]=c.instID
  local hp,atk=c.hp,c.atk;if not baseOnly then hp,atk=B.attributes(s,c,shared)end
  local view=require('offline/PowerField').cardView(c)
  views[c.instID]={pHeroDesc=assert(card_hero_desc[c.resID]),m_iResID=c.resID,m_chUltiSkillLevel=c.ultiSkillLv,
   m_uLevel=c.level,m_iStudyLeaderSkillID=view.leaderSkillID,m_iSkillList=view.skillList,m_iLeaderSkillPos=view.activeSkillPos,
   GetHp=function()return hp end,GetAtk=function()return atk end}
 end
 local prac,js=accountExtra(s)
 local providers={card_bp=card_bp,CardLogic={GetCard=function(_,id)return views[id]end},
  CommonFunc={IsMainCard=function(_,id)return main(id)end},
  TrumpLogic={GetExclusiveTrumpBp=function(id)
   for _,v in ipairs(s.Trump and s.Trump.list or {})do local d=card_trump_desc[v.id*1000+v.level]
    if d and d.HeroID%1000==byID[id].resID%1000 then return d.Bp end
   end;return 0
  end},EquipModel={GetEquipBpByInstId=function(_,id)return B.equipment(s,byID[id])end},
  RuneLogic={getGainBpByCard=function(_,res)
   local r=require('offline/RuneEquipment').character(s,res%1000);return r and r.bp or 0
  end},PracticeLayer={getCurPracBp=function()return prac end},JinshenLogic={getBpByJinshen=function()return js end}}
 local team={teammemberList=ids,GetLeaderCard=function()return views[leader]end}
 require('offline/BattlePowerFormula')(team,baseOnly,providers)
 assert(type(team.teambp)=='number'and team.teambp>=0 and team.teambp<=4294967295,'主队战力超出原整数协议范围')
 return team.teambp
end
-- Content-checked derived score, NOT a battle snapshot. One bounded entry per
-- live account; mutable dependencies are compared even after in-place edits.
-- Original tables are immutable per Lua session; a config reload must invalidate.
local cached=setmetatable({},{__mode='k'})
-- One detached value-keyed witness also covers a restored/cloned account.
-- Matching still compares EVERY dependency; state identity is never trusted.
-- This is a derived score only, not any battle state or current HP.
local recent
function B.inputs(s,roster,leader,baseOnly)
 local cards={}
 for _,m in ipairs(roster or{})do local c=require('offline/CardIndex').find(s,m.instID);if c then cards[#cards+1]=c end end
 return {cards=cards,roster=roster,leader=leader,baseOnly=baseOnly or false,
  mainTeam=s.team,roleLevel=s.role.level,vip=s.role.vipLevel,
  assemble=s.assembleCollection,Trump=s.Trump,fofa=s.fofa,collections=s.collections,
  rune=require('offline/RuneEquipment').powerInput(s,cards),practice=s.practice,jinshen=s.jinshen,pvp=s.pvpInfo,
  rankPoints=require('offline/FeatureEconomy').points(s,card_cs_pb.POINTS_PVP_RANK),
  rules=require('offline/TrumpEffectsRules').revision,groupRules=require('offline/TeamGroupData').revision}
end
function B.invalidate(s)recent=nil;if s then cached[s]=nil else cached=setmetatable({},{__mode='k'})end end
function B.derived(s,roster,leader,baseOnly)
 roster=roster or s.team;leader=leader or s.leader
 local key=B.inputs(s,roster,leader,baseOnly);local old=cached[s]
 if old and require('offline/TrumpProfiles').equal(old.key,key)then recent=old;return old.value end
 if recent and recent~=old and require('offline/TrumpProfiles').equal(recent.key,key)then cached[s]=recent;return recent.value end
 local value=B.calculate(s,roster,leader,baseOnly)
 recent={key=require('offline/Tasks').clone(key),value=value};cached[s]=recent
 return value
end
function B.refresh(O)
 local n=B.derived(O.state);local s=O.state
 if s.role.bp==n and s.battlePower and s.battlePower.version==B.version then return false end
 s.role.bp=n;s.battlePower={version=B.version,revision=(s.battlePower and s.battlePower.revision or 0)+1};return true
end
function B.messages(O,before)
 if before and before.role and before.role.bp==O.state.role.bp then return {}end
 local m=O.response(card_cs_pb.ATTR_UPDATE,'attr',{attrs={{type=card_cs_pb.BP,val=O.state.role.bp}}})
 marks[m]={bp=O.state.role.bp,revision=O.state.battlePower.revision};return {m}
end
function B.accept(msg)
 -- An old decoded/unmarked BP notice still cannot write a stale derived cache.
 if Offline and Offline.state and msg.msg2c.type==card_cs_pb.ATTR_UPDATE then
  for _,v in ipairs(msg.msg2c.attr.attrs)do if v.type==card_cs_pb.BP and v.val~=Offline.state.role.bp then return false end end
 end
 local v=marks[msg];if not v then return true end
 if used[msg]or not Offline.state.battlePower or v.revision~=Offline.state.battlePower.revision or v.bp~=Offline.state.role.bp then return false end
 used[msg]=true;return true
end
function B.canClient(self)
 for _,id in ipairs(self.teammemberList)do if id and id~=0 and id~=INVALID_CARD_INST_ID and not Offline.find(id)then return false end end;return true
end
function B.clientTeam(self,baseOnly)
 local rows={};for pos,id in ipairs(self.teammemberList)do if id and id~=0 and id~=INVALID_CARD_INST_ID then rows[#rows+1]={instID=id,arrayPos=pos}end end
 self.teambp=B.derived(Offline.state,rows,self:GetLeader(),baseOnly);return self.teambp
end
local calculateStatic=B.calculate
function B.calculate(...)return require('offline/TrumpEffectCatalog').withStatic(calculateStatic,...)end
return B
