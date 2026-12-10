-- Local-only arena. No network or ordinary mission/HAVOC settlement.
local A={version=1,botVersion=5};local Work=require('offline/TrustWork')
function A.botEligible(c)
 local h=c and card_hero_desc[c.resID]
 return h and(h.Type==1 or h.Type==2)and c.resID%1000~=901 and c.resID%1000~=902 and c.resID%1000~=903
end
local F=require('offline/BattleFormation');local BS=require('offline/BattleSkills')
local function clone(v)
 if type(v)~='table'then return v end
 local out={};for k,x in pairs(v)do Work.check('arena-copy');out[k]=type(x)=='table'and clone(x)or x end
 return out
end
function A.tier(r)
 if r<1200 then return '青铜'elseif r<1600 then return '白银'elseif r<1800 then return '黄金'
 elseif r<2000 then return '铂金'elseif r<2200 then return '钻石'else return '王者'end
end
local function ensure(s)
 if not s.localArena then s.localArena={version=1,rating=1000,serial=0,wins=0,losses=0,reports={}}end
 local a=s.localArena
 assert(a.version==1 and type(a.reports)=='table'and type(a.rating)=='number'and a.rating>=0,'本地竞技场存档无效')
 return a
end
-- Arena commands only update their own ledger, the prize balance and points.
-- Match setup only replaces its ticket, leaving the old reports available.
function A.snapshot(state,key,withRewards)
 local out={}
 for k,v in pairs(state)do out[k]=v end
 if state[key]then
  local mode={}
  for k,v in pairs(state[key])do mode[k]=v end
  out[key]=mode
  if withRewards then
   mode.reports={}
   for i,row in ipairs(state[key].reports)do mode.reports[i]=row end
   mode.quota=clone(mode.quota)
  end
 end
 if withRewards then
  out.role=clone(state.role)
  out.missionAwards=clone(state.missionAwards)
 end
 return out
end
local function transaction(O,fn,withRewards)
 assert(not Work.busy()or Work.running(),'战斗正在结算，请稍后进入竞技场')
 local old=O.state;O.state=A.snapshot(old,'localArena',withRewards)
 local ok,result=xpcall(function()local out=fn(ensure(O.state));O.save(nil,old);return out end,debug.traceback)
 if not ok then O.state=old;error(result)end
 return result
end
function A.init(O)
 if not O.state.localArena then transaction(O,function()return true end)end
end
function A.profile(O)
 A.init(O)
 return clone(ensure(O.state))
end
function A.rank(O)
 A.init(O)
 local a=ensure(O.state);local list={}
 for i=1,30 do list[#list+1]={name='天宫试炼者'..i,rating=800+i*60,bot=true}end
 list[#list+1]={name=O.state.role.name or '我',rating=a.rating,bot=false}
 table.sort(list,function(x,y)if x.rating==y.rating then return not x.bot and y.bot end;return x.rating>y.rating end)
 return list
end
local function roster(O,members,leader,serial)
 local run={id=41100301,serial=serial,freshFormation=true,assembleBonus=require('offline/Assemble').total(O.state)}
 local req={missionID=run.id,fightCount=1,cardArray={members=members,leaderInst=leader}}
 local savedTeam,savedLeader=O.state.team,O.state.leader
 O.state.team=clone(members);O.state.leader=leader
 local ok,rows=xpcall(function()return F.prepare(O,run,req,1)end,debug.traceback)
 O.state.team=savedTeam;O.state.leader=savedLeader
 if not ok then error(rows)end
 assert(#rows>0 and #rows<=5,'请在主页设置1到5名参战角色')
 local units={}
 for _,e in ipairs(rows)do local c=e.card;local combat=e.combat
  units[#units+1]={instID=c.instID,camp=0,pos=e.member.arrayPos,resid=c.resID,
   hp=combat.maxhp,maxhp=combat.maxhp,atk=combat.atk,skill=combat.skill,ulti=combat.ulti,
   skillLevel=c.ultiSkillLv or 1,base=c,fofaEffects=e.fofaEffects,trumpEffects=e.trumpEffects,
   practiceSnapshot=e.practiceSnapshot,talents=e.talents,prof=card_hero_desc[c.resID].Prof}
 end
 assert(#members==#units,'阵容中存在无效卡牌')
 local found=false;for _,u in ipairs(units)do if u.instID==leader then found=true end end
 assert(found,'请在主页设置有效队长')
 return units,run
end
-- Shared opponent builder: activity wars use the same complete combat roster
-- without touching arena ratings, match tickets or arena rewards.
local botPools=setmetatable({},{__mode='k'})
function A.botLineup(O,index,serial,excluded)
 assert(type(index)=='number'and index%1==0 and index>=1 and index<=30,'人机编号无效')
 local source=require('offline/MaxBot').state(O)
 local all=botPools[source]
 if not all then
  all={}
  for _,card in ipairs(source.cards)do if A.botEligible(card)then all[#all+1]=card end end
  table.sort(all,function(x,y)return x.instID<y.instID end)
  botPools[source]=all
 end
 local pool=all
 if excluded then
  pool={}
  for _,card in ipairs(all)do if not excluded[card.resID%1000]then pool[#pool+1]=card end end
 end
 assert(#pool>0,'没有可用的人机角色模板')
 return require('offline/ArenaBotTeams').build(pool,serial,index),source
end
function A.opponent(O,index,serial,attack,excluded,wantPower)
  local lineup,source=A.botLineup(O,index,serial,excluded)
  local botState={};for k,v in pairs(source)do botState[k]=v end
  botState.cards=lineup.cards
  local botO={state=botState}
  function botO.find(id)for _,c in ipairs(botState.cards)do if c.instID==id then return c end end end
  local bots=roster(botO,lineup.members,lineup.leader,serial)
  local scale=1
  local enemies={};for _,u in ipairs(bots)do
   local enemy=clone(u);enemy.camp=1;enemy.boss=false;enemies[#enemies+1]=enemy
  end
  local aura=require('offline/PowerFieldCombat').snapshot(lineup.cards,lineup.leader,1)
  local pending={ticket=serial,name='天宫试炼者'..index,rating=800+index*60,enemies=enemies,index=index,botVersion=A.botVersion,scale=scale,
   formationName=lineup.name,formationGroups=clone(lineup.groups),enemyPowerField=aura,enemyJinshen=require('offline/JinshenEffects').snapshot(source)}
 if wantPower then
  pending.formationCharacters={};for _,c in ipairs(lineup.cards)do pending.formationCharacters[#pending.formationCharacters+1]=c.resID%1000 end
  pending.teamPower=require('offline/BattlePower').calculate(botState,lineup.members,lineup.leader)
 end
 return clone(pending),wantPower and lineup or nil
end
-- Build the current survivors of an arbitrary local account as the enemy side.
function A.teamOpponent(O,team,serial)
 local units=roster(O,team.members,team.leader,serial)
 local enemies,cards={},{};for _,u in ipairs(units)do local c=clone(u);c.camp=1;c.boss=false;enemies[#enemies+1]=c;cards[#cards+1]=u.base end
 return {enemies=enemies,enemyPowerField=require('offline/PowerFieldCombat').snapshot(cards,team.leader,1),
  enemyJinshen=require('offline/JinshenEffects').snapshot(O.state)}
end
function A.match(O,botIndex)
 return transaction(O,function(a)
  local attack=a.attackTeam or{members=O.state.team,leader=O.state.leader}
  a.serial=a.serial+1
  local index=botIndex or math.max(1,math.min(30,math.floor((a.rating-800)/60)+(a.serial%3)-1))
  a.pending=A.opponent(O,index,a.serial,attack)
  return clone(a.pending)
 end)
end
local function calculateBattle(O,pending,serial,team)
 local p=card_cs_pb
 local allies,run
 if pending.journey then allies,run=clone(pending.journey),{}
 else allies,run=roster(O,team and team.members or O.state.team,team and team.leader or O.state.leader,serial) end
 local raid=pending.realmRaid
 local enemies=clone(pending.enemies);local seed=(O.state.seed+serial*7919)%2147483646+1
 -- Use formation slots, not member storage order. Both local arena modes
 -- share this schedule; damage is resolved in the same order as playback.
 local slots={{},{}}
 for camp,units in ipairs({allies,enemies})do for _,u in ipairs(units)do
  assert(type(u.pos)=='number'and u.pos%1==0 and u.pos>=1 and u.pos<=6 and not slots[camp][u.pos],'竞技场站位无效')
  slots[camp][u.pos]=u
 end end
 local function rand(n)seed=seed*48271%2147483647;return seed%n+1 end
 local saved={version=1,round=0,units={},teamGroupVersion=1,practiceVersion=not pending.journey and 1 or nil,
  normalTargetVersion=require('offline/NormalTargets').version,
  settlementVersion=require('offline/BattleSettlement').version,
  jinshen=not pending.journey and require('offline/JinshenEffects').snapshot(O.state) or nil}
 require('offline/BattleSettlement').mark(saved)
 local effects=require('offline/TrumpEffects')
 local context=effects.open(allies,enemies,saved,p,rand,{stage=1,pvp=raid==nil,first=true,realmRaid=raid~=nil,
  talentBattle=run.talentBattle,powerField=run.powerField,powerFieldStatic=run.powerFieldStatic,
  enemyPowerField=pending.enemyPowerField,enemyPowerFieldStatic={},enemyJinshen=pending.enemyJinshen,
   journeyStats=pending.journey~=nil and pending.journeyStats==true})
 if raid~=nil then
  context.damageTotals={[0]=0,[1]=0}
  for _,u in ipairs(enemies)do u.fx.uses.realmRaidRebirth=u.raidRevived end
  for _,u in ipairs(allies)do
   u.maxhp=math.floor(u.maxhp*(100+raid)/100);u.hp=u.maxhp
   u.atk=math.floor(u.atk*(100+raid)/100)
   u.raidStats={physicalResistPct=raid,magicResistPct=raid}
  end
 end
 local result={type=p.PK_LADDER,winnerCamp=p.CAMP_ENEMY,rounds={},star=0,
  hurtOutput={self=0,enemy=0},array={selfArray=F.presentArray(effects.initial(allies)),enemyArray=F.presentArray(effects.initial(enemies))},
  ladder={pvpScore=0,pvpHonour=0,revenge=0}}
 local stream=O.arenaStream
 if stream then stream:begin(clone(result));require('offline/TrustWork').pause()end
 for round=1,30 do
  if stream then stream:wait(round)end
  require('offline/TrustWork').check('arena-round',true)
  if #BS.alive(allies)==0 or #BS.alive(enemies)==0 then break end
  local actions={}
  local function append(action)
   if not action then return end;actions[#actions+1]=action
   for _,target in ipairs(action.targets or {})do for _,e in ipairs(target.effects or {})do
    if e.type==p.HURT or e.type==p.HURT_CRIT or(e.type==p.AUTOHEAL and e.val<0)then
     local key=target.camp==1 and 'self'or 'enemy';result.hurtOutput[key]=result.hurtOutput[key]+math.abs(e.val)
    end
   end end
  end
  local function appendAll(list)for _,v in ipairs(list or {})do append(v)end end
  appendAll(effects.beginRound(context))
  for pos=1,6 do for turn=0,1 do
   local camp=pending.firstCamp==1 and (1-turn) or turn
   local u=slots[camp+1][pos]
   if u then local own=camp==0 and allies or enemies;local foe=camp==0 and enemies or allies
    require('offline/TrustWork').check('arena-action',true)
    local action,extra=effects.perform(context,u,own,foe,round,card_active_skill_desc);append(action);appendAll(extra)
   end
  end
  end
  appendAll(effects.endRound(context));if #actions==0 then append(effects.idle(context))end
  if #actions>0 then
   result.rounds[#result.rounds+1]={actions=actions}
   if stream then stream:publish(clone(result.rounds[#result.rounds]));require('offline/TrustWork').pause()end
  end
 end
 -- Timeout is a loss, never a fabricated victory.
 local won=#BS.alive(enemies)==0 and (raid~=nil or #BS.alive(allies)>0)
 if pending.challengeRules and #BS.alive(enemies)>0 and #BS.alive(allies)>0 then
  won=result.hurtOutput.self>result.hurtOutput.enemy
  result.challengeTie=result.hurtOutput.self==result.hurtOutput.enemy
 end
 result.winnerCamp=won and p.CAMP_SELF or p.CAMP_ENEMY;result.star=won and 3 or 0
 for _,pair in ipairs({{allies,result.array.selfArray},{enemies,result.array.enemyArray}})do
  local by={};for _,u in ipairs(pair[1])do by[u.pos]=u.hp end
  for _,v in ipairs(pair[2])do v.lefthp=assert(by[v.arrayPos])end
 end
 if stream then stream:complete()end
 if raid~=nil then
  local remaining={}
  for _,u in ipairs(enemies)do
   remaining[u.pos]={id=u.resid,hp=u.hp,revived=u.fx.uses.realmRaidRebirth}
  end
  result.hurtOutput.self=context.damageTotals[0]
  result.hurtOutput.enemy=context.damageTotals[1]
  return result,won,{enemies=remaining,damage=context.damageTotals[0]}
 end
 return result,won
end
local function battle(...)
 -- Configuration is immutable during synchronous settlement. Validate once
 -- for the whole battle, rather than rescan the catalog for every hit.
 return require('offline/TrumpEffectCatalog').withStatic(calculateBattle,...)
end
function A.challenge(O,ticket,team)
 local a=ensure(O.state)
 if a.last and a.last.ticket==ticket then return clone(a.last)end
 local result=transaction(O,function(current)
  local pending=assert(current.pending,'请先匹配人机对手')
  assert(ticket==pending.ticket,'对手已刷新，请重新挑战')
  local fight,won=battle(O,pending,ticket,team)
  if O.arenaStream then O.arenaStream:waitSettlement()end
  local before=current.rating
  local expected=1/(1+10^((pending.rating-before)/400))
  local delta=math.floor(32*((won and 1 or 0)-expected)+0.5)
  delta=won and math.max(1,delta)or math.min(-1,delta)
  current.rating=math.max(0,before+delta)
  if won then current.wins=current.wins+1 else current.losses=current.losses+1 end
  local reward=won and 10000 or 2000
  require('offline/FeatureEconomy').money(O.state,'by',reward)
  require('restable/card_pvp_match_paramdesc')
  local honour=0;local score=before*100
  for _,d in ipairs(card_pvp_match_paramdesc)do if score>=d.RankMin and score<=d.RankMax then honour=won and d.WinPoint or d.LossPoint;break end end
  local economy=require('offline/FeatureEconomy');honour=math.min(honour,4294967295-economy.points(O.state,card_cs_pb.POINTS_PVP))
  O.state.missionAwards=O.state.missionAwards or {points={}}
  economy.point(O.state,card_cs_pb.POINTS_PVP,honour)
  fight.ladder.pvpScore=(current.rating-before)*100
  local record={ticket=ticket,name=pending.name,won=won,ratingBefore=before,rating=current.rating,reward=reward,time=os.time(),targetRating=pending.rating,botIndex=pending.index}
  table.insert(current.reports,1,record);while #current.reports>30 do table.remove(current.reports)end
  current.last=clone(record);current.last.battle=fight;current.pending=nil
  return clone(current.last)
 end,true)
 if O.propertyMessages and O.emit then
  for _,m in ipairs(O.propertyMessages(O.state.role))do O.emit(m)end
  if O.schedule then O.schedule()end
 end
 return result
end
function A.battle(O,pending,serial,team)
 if pending.putian then
  return require('offline/PutianBattle').battle(pending.selfSnapshot,pending.snapshot,serial,pending.firstCamp)
 end
 return battle(O,pending,serial,team)
end
local match=A.match
function A.match(...)return require('offline/TrumpEffectCatalog').withStatic(match,...)end
return A
