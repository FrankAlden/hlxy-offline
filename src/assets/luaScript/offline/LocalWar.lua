-- Single-player activity wars: independent ledger, real combat, atomic receipts.
local W={version=1};local R=require('offline/LocalWarRules')
local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
local A=require('offline/LocalArena');local Work=require('offline/TrustWork')
local function copy(v)
 if type(v)~='table'then return v end
 local out={};for k,x in pairs(v)do Work.check('war-copy');out[k]=type(x)=='table'and copy(x)or x end
 return out
end
W.copy=copy
local function uint(n)return E.uint(n)end
local function root(O)
 local s=O.state
 if not s.localWar then s.localWar={version=W.version,serial=0,modes={}}end
 local a=s.localWar
 assert(a.version==W.version and uint(a.serial)and type(a.modes)=='table','活动战存档无法确认，未覆盖原记录')
 return a
end
local function resetMap(v,key)
 v.owners={}
 if key=='world'then
  for id,d in pairs(world_fight_city)do
   local region=math.floor(id/1000)
   v.owners[tostring(id)]=d.CityType==0 and d.CampID or(region~=v.camp and region<=3 and region or 0)
  end
 end
end
local function mode(O,key)
 R.mode(key);R.load();local a=root(O);local v=a.modes[key]
 if not v then
  v={revision=0,round=1,enrolled=false,camp=0,battles=0,wins=0,losses=0,streak=0,bestStreak=0,
   score=0,rivals={},owners={},reports={},boxDraws=0,seed=(O.state.seed+key:len()*7919)%2147483646+1}
  if key=='putian'then v.competition='putian'end
  a.modes[key]=v
 end
 assert(uint(v.revision)and uint(v.round)and v.round>0 and type(v.enrolled)=='boolean'
  and uint(v.camp)and uint(v.battles)and uint(v.wins)and uint(v.losses)
  and v.wins+v.losses==v.battles and uint(v.streak)and uint(v.bestStreak)
  and uint(v.score)and type(v.rivals)=='table'and type(v.owners)=='table'
  and type(v.reports)=='table'and uint(v.boxDraws)and uint(v.seed)and v.seed>0,'活动战记录无法确认，未重置')
 return v,a
end
function W.validateTeam(O,team)
 assert(type(team)=='table'and type(team.members)=='table'and #team.members>=1 and #team.members<=5,'请设置1到5张参战卡牌')
 require('offline/DeploymentUnique').validate(O,team.members)
 local pos,leader={},false
 for _,m in ipairs(team.members)do
  local c=assert(O.find(m.instID),'卡牌已不在背包');local h=assert(card_hero_desc[c.resID])
  assert(h.Type==1 or h.Type==2,'该卡牌不能参战')
  assert(uint(m.arrayPos)and m.arrayPos>=1 and m.arrayPos<=6 and not pos[m.arrayPos],'参战站位重复或无效')
  pos[m.arrayPos]=true;if m.instID==team.leader then leader=true end
 end
 assert(leader,'请设置有效队长');return true
end
local function team(O,v)
 local a=v.team or{members=O.state.team,leader=O.state.leader}
 W.validateTeam(O,a);return a
end
local function gate(O,key)
 R.mode(key);assert(O.state.role.level>=R.minLevel,'活动战60级开放')
end
local function beforeResources(O)
 local out={scores=copy(O.state.scores),cards={},missionAwards={points=copy(O.state.missionAwards.points or{})}}
 for _,c in ipairs(O.state.cards)do out.cards[c.instID]=true end
 return out
end
local function shallow(t)
 local out={}
 for k,v in pairs(t)do out[k]=v end
 return out
end
-- An operation owns one war mode. Prior replay bodies are immutable and the
-- replay lists can append or trim without copying those bodies.
local function snapshot(old,key,modeFieldsOnly)
 local candidate={}
 for k,v in pairs(old)do
  candidate[k]=(modeFieldsOnly or k=='localWar') and v or copy(v)
 end
 local war=old.localWar
 if not war then return candidate end
 local nextWar=shallow(war)
 nextWar.modes=shallow(war.modes)
 candidate.localWar=nextWar
 local saved=war.modes[key]
 if not saved then return candidate end
 local v=shallow(saved)
 nextWar.modes[key]=v
 if modeFieldsOnly then return candidate end
 for k,x in pairs(v)do
  if k=='challengeReplays' or k=='relayReplays'then v[k]=shallow(x)
  elseif k~='last' then v[k]=copy(x) end
 end
 return candidate
end
local function tx(O,key,fn,resources,modeFieldsOnly,deferSave)
 assert(not Work.busy()or Work.running(),'战斗正在结算，请稍后')
 gate(O,key);assert(not O.taskTransaction and not O.sendRollback,'活动请求不能嵌套提交')
 local old=O.state;O.state=snapshot(old,key,modeFieldsOnly)
 local oldTransaction=O.taskTransaction;O.taskTransaction={save=false,now=T.now(O)}
 local ok,value=xpcall(function()
  local v,a=mode(O,key);local before=resources and beforeResources(O)
  local result=copy(fn(v,a))
  local notices=resources and E.resources(O,before)or{}
  O.taskTransaction=oldTransaction;if not deferSave then O.save(nil,old)end
  for _,m in ipairs(notices)do O.emit(m)end
  return result
 end,debug.traceback)
 O.taskTransaction=oldTransaction
 if not ok then O.state=old;error(value)end
 if not deferSave and O.schedule then O.schedule()end
 return value
end
function W.profile(O,key)
 gate(O,key)
 if not O.state.localWar or not O.state.localWar.modes[key]then tx(O,key,function()return true end,nil,true)end
 local v=mode(O,key);local out={}
 for k,x in pairs(v)do
  if key=='putian'and k=='bracket'then
   local view={};for field,value in pairs(x)do if field~='entrants'then view[field]=copy(value)end end
   view.entrants={}
   for id,entrant in pairs(x.entrants)do
    local summary={};for field,value in pairs(entrant)do if field~='snapshots'then summary[field]=copy(value)end end
    view.entrants[id]=summary
   end
   out.bracket=view
  elseif k~='last'and k~='pending'and k~='challengeReplays'and k~='relayReplays'and k~='registrationSnapshots'then out[k]=copy(x)end
 end
 out.team=copy(v.team or{members=O.state.team,leader=O.state.leader})
 if key=='world' then out.worldTeamSaved=v.team~=nil end
 if R.isTournament(key)then out.challengeTeams=W.challengeTeams(O,v) end
 if R.mode(key).guild then out.guildTeams=require('offline/GuildRelay').teams(O,v)end
 out.hasReplay=v.last~=nil;out.pending=v.pending and{ticket=v.pending.ticket,target=v.pending.target}or nil
 out.boxes=key=='camp'and E.points(O.state,card_cs_pb.POINTS_BOX_ZYZ)or 0
 return out
end
function W.setTeam(O,key,value)
 W.validateTeam(O,value)
 return tx(O,key,function(v)
  assert(not v.guildLocked,'战场内不能调整队伍，请先退出战场')
  v.team=copy(value)
  if R.mode(key).guild then
   v.guildTeams=shallow(v.guildTeams or {})
   v.guildTeams[1]=copy(value);v.guildSurvivors=nil
  end
  v.pending=nil;v.revision=v.revision+1;return true
 end,nil,true)
end
-- The tournament keeps three independent lineups; legacy team remains slot one.
function W.challengeTeams(O,v)
 local teams=copy(v.challengeTeams or {})
 if not teams[1] then teams[1]=copy(v.team or {members=O.state.team,leader=O.state.leader}) end
 return teams
end
function W.validateChallengeTeams(O,teams,requireAll)
 local used={}
 for i=1,3 do
  local t=teams[i]
  if t and t.members and #t.members>0 then
   W.validateTeam(O,t)
   for _,m in ipairs(t.members)do
    local c=assert(O.find(m.instID));local character=c.resID%1000
    assert(not used[character],'擂台三个阵容不能重复上阵同一角色')
    used[character]=true
   end
  else assert(not requireAll,'请先设置三个擂台阵容，每个至少一张卡牌') end
 end
 return true
end
function W.setChallengeTeam(O,index,value,expectedRevision,key)
 key=key or 'challenge';assert(R.isTournament(key),'阵容类型无效')
 assert(uint(index) and index>=1 and index<=3,'阵容编号无效')
 if value and value.members and #value.members>0 then W.validateTeam(O,value) else value=nil end
 local saved=O.state.localWar and O.state.localWar.modes[key]
 assert(expectedRevision==nil or saved and saved.revision==expectedRevision,'阵容页面已过期，请重新选择')
 if saved and require('offline/TrumpProfiles').equal(W.challengeTeams(O,saved)[index],value)then return true end
 return tx(O,key,function(v)
  assert(expectedRevision==nil or v.revision==expectedRevision,'阵容页面已过期，请重新选择')
  local teams=W.challengeTeams(O,v)
  local function duplicates(list)
   local used,count={},0
   for i=1,3 do local t=list[i];if t and t.members and #t.members>0 then
    W.validateTeam(O,t)
    for _,m in ipairs(t.members)do local id=O.find(m.instID).resID%1000;if used[id]then count=count+1 end;used[id]=true end
   end end
   return count
  end
  local before=duplicates(teams);teams[index]=copy(value)
  if before>0 then assert(duplicates(teams)<=before,'不能增加重复角色，请先调整旧阵容')else W.validateChallengeTeams(O,teams,false)end
  v.challengeTeams=teams;v.team=copy(teams[1]);v.pending=nil;v.revision=v.revision+1;return true
 end,nil,true)
end
-- Swap adjacent tournament formations in a single saved transaction.
function W.swapChallengeTeams(O,index,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 assert(uint(index)and index>=1 and index<3,'阵容顺序无效')
 return tx(O,key,function(v)
  local teams=W.challengeTeams(O,v)
  teams[index],teams[index+1]=teams[index+1],teams[index]
  if not teams[1]then teams[1]={members={},leader=0}end
  for i=1,3 do local t=teams[i];if t and t.members and #t.members>0 then W.validateTeam(O,t)end end
  v.challengeTeams=teams;v.team=copy(teams[1]);v.pending=nil;v.revision=v.revision+1
  return true
 end,nil,true)
end
function W.setGuildTeam(O,key,index,value)
 assert(R.mode(key).guild and uint(index) and index>=1 and index<=5,'帮战阵容编号无效')
 if value and value.members and #value.members>0 then W.validateTeam(O,value)else value=nil end
 return tx(O,key,function(v)
  assert(not v.guildLocked,'战场内不能调整队伍，请先退出战场')
  local G=require('offline/GuildRelay');local teams=G.teams(O,v);teams[index]=copy(value)
  G.validate(O,teams,5,W.validateTeam);v.guildTeams=teams;v.team=copy(teams[1]);v.guildSurvivors=nil;v.pending=nil;v.revision=v.revision+1;return true
 end,nil,true)
end
function W.enterGuild(O,key,target)
 assert(R.mode(key).guild,'帮战类型无效');R.target(key,target)
 return tx(O,key,function(v)
  local G=require('offline/GuildRelay');local teams=G.teams(O,v);G.validate(O,teams,G.limit(target),W.validateTeam)
  if v.guildTarget~=target then v.guildSurvivors=nil end
  v.guildTarget=target;v.guildLocked=true;v.revision=v.revision+1;v.pending=nil;return true
 end,nil,true)
end
function W.leaveGuild(O,key)
 return tx(O,key,function(v)v.guildLocked=false;v.revision=v.revision+1;v.pending=nil;return true end,nil,true)
end
function W.enroll(O,key,camp,newRound)
 gate(O,key);local cfg=R.mode(key)
 local max=key=='world'and 3 or(key=='camp'and 2 or 1)
 assert(uint(camp)and camp>=1 and camp<=max,'阵营选择无效')
 return tx(O,key,function(v)
  if cfg.guild then require('offline/LocalGuild').ensure(O,true)end
  if R.isTournament(key)then W.validateChallengeTeams(O,W.challengeTeams(O,v),true)end
  if v.enrolled and not newRound then assert(v.camp==camp,'切换阵营需要开始新战局');return true end
  if v.enrolled then v.round=v.round+1 end
  assert(uint(v.round),'战局编号超出范围')
  v.enrolled=true;v.camp=camp;v.streak=0;v.score=0;v.rivals={};v.pending=nil;v.revision=v.revision+1
  if key=='world' then v.worldActivity=nil end
  resetMap(v,key);if cfg.guild then v.guildSurvivors=nil end;if R.isTournament(key)then require('offline/ChallengeBracket').init(O,v,false)end;return true
 end)
end
function W.signupWorld(O,camp)
 local v=mode(O,'world')
 assert(v.team,'报名前请先保存群雄逐鹿阵容')
 W.validateTeam(O,v.team)
 return W.enroll(O,'world',camp,false)
end

local function worldActivity(v,now)
 local a=v.worldActivity or {moves=0,seconds=0}
 local city=a.city or v.camp*1000+1
 local seconds=a.seconds
 if a.started and v.owners[tostring(city)]==v.camp then
  seconds=seconds+math.max(0,now-a.started)
 end
 local fought=a.fought
 if not fought then
  for _,report in ipairs(v.reports)do
   if report.round==v.round and report.selfReport then fought=true;break end
  end
 end
 return {city=city,moves=a.moves,seconds=seconds,stationed=a.started~=nil,
   participated=fought==true or a.moves>=3 or seconds>=120}
end

function W.worldActivity(O)
 return worldActivity((mode(O,'world')),T.now(O))
end

function W.moveWorld(O,id,revision)
 return tx(O,'world',function(v)
  assert(v.enrolled and revision==v.revision,'战场已变化，请重新选择')
  local current=worldActivity(v,T.now(O))
  assert(id~=current.city and v.owners[tostring(id)]==v.camp,'只可移动到相邻的己方城池')
  local adjacent=false
  for _,nextID in ipairs(world_fight_city[current.city].NearCity)do
   if nextID==id then adjacent=true;break end
  end
  assert(adjacent,'只可移动到相邻的己方城池')
  v.worldActivity={city=id,moves=current.moves+1,seconds=current.seconds,
    fought=v.worldActivity and v.worldActivity.fought}
  v.revision=v.revision+1;v.pending=nil
  return true
 end,nil,true)
end

function W.stationWorld(O,id,station,revision)
 return tx(O,'world',function(v)
  assert(v.enrolled and revision==v.revision,'战场已变化，请重新选择')
  local now=T.now(O)
  local current=worldActivity(v,now)
  assert(id==current.city and world_fight_city[id].CityType>0 and v.owners[tostring(id)]==v.camp,
    '只能驻守当前所在的己方非主城')
  assert(station~=current.stationed,'驻守状态已变化')
  v.worldActivity={city=id,moves=current.moves,seconds=current.seconds,
    fought=v.worldActivity and v.worldActivity.fought,started=station and now or nil}
  v.revision=v.revision+1;v.pending=nil
  return true
 end,nil,true)
end

function W.worldReachable(v,id)
 if not v.enrolled or v.owners[tostring(id)]==v.camp then return false end
 for _,nextID in ipairs(world_fight_city[id].NearCity)do
  if nextID~=0 and v.owners[tostring(nextID)]==v.camp then return true end
 end
 return false
end

function W.reachable(O,key,id)
 local v=mode(O,key);if not v.enrolled then return false end
 R.target(key,id)
 if R.isTournament(key)then
  return not v.champion and not v.eliminated and not v.ended and not (v.bracket and v.bracket.spectator) and id==(v.stage or 1)
 end
 return key~='world' or W.worldReachable(v,id)
end
function W.preview(O,key,id)
 local v=mode(O,key);local d=R.target(key,id)
 return {id=id,name=d.name,tier=d.tier,reachable=W.reachable(O,key,id),
  owner=v.owners[tostring(id)]or 0,win=R.rewards(key,id,true,v.streak+1),loss=R.rewards(key,id,false,0)}
end
local function identity(team)
 local a={tostring(team.leader)}
 for _,m in ipairs(team.members)do a[#a+1]=m.instID..':'..m.arrayPos end
 return table.concat(a,'/')
end
function W.prepare(O,key,id,deferSave)
 return require('offline/TrumpEffectCatalog').withStatic(function()
 return tx(O,key,function(v,a)
  assert(v.enrolled,'请先报名并选择阵营');assert(W.reachable(O,key,id),'请从己方相邻据点推进，或重新选择战场')
  local d=R.target(key,id);local attack=copy(key=='putian'and assert(v.registrationTeams,'请先报名') [1]or team(O,v))
  if R.isTournament(key)then require('offline/ChallengeBracket').ensure(O,v)end
  a.serial=a.serial+1;assert(uint(a.serial),'战斗编号超出范围')
  local index=math.min(30,d.tier*3+(a.serial%5)+1)
  local enemy,teams,opponents,relay,opponentID;local scale=1
  if R.isTournament(key)then
   local C=require('offline/ChallengeBracket');C.ensure(O,v)
   teams=key=='putian'and copy(v.registrationTeams)or W.challengeTeams(O,v);if key~='putian'then W.validateChallengeTeams(O,teams,true)end
   local name;opponents,name,opponentID=C.player(O,v,teams);enemy=opponents[1];enemy.name=name
  elseif R.mode(key).guild then
   local G=require('offline/GuildRelay');G.validate(O,G.teams(O,v),G.limit(id),W.validateTeam)
   relay=G.prepare(O,v,id,a.serial);enemy={}
  else enemy=A.opponent(O,index,a.serial,attack)end
  if not R.isTournament(key)then enemy.name=(key=='camp'and(v.camp==1 and '白虎' or '青龙')or d.name)..'守将' end
  v.revision=v.revision+1
  v.pending={ticket=a.serial,round=v.round,target=id,revision=v.revision,team=attack,
   teamKey=identity(attack),opponent=enemy,teams=teams,opponents=opponents,relay=relay,opponentID=opponentID}
  return {ticket=a.serial,name=enemy.name,target=id,scale=scale}
 end,nil,not R.isTournament(key),deferSave)
 end)
end
local function grant(O,awards)
 for _,v in ipairs(awards)do
  if v.kind=='by'or v.kind=='tb'then E.money(O.state,v.kind,v.num)
  elseif v.kind=='point'then E.point(O.state,v.id,v.num)
  elseif v.kind=='score'then E.score(O.state,v.id,v.num)
  elseif v.kind=='card'then E.card(O,v.id,v.num)else error('活动奖励类型无效')end
 end
end
local function random(v,n)v.seed=v.seed*48271%2147483647;return v.seed%n+1 end
local function retaliation(v)
 local candidates={}
 for _,id in ipairs(R.targets('world'))do if v.owners[tostring(id)]==v.camp then
  for _,nextID in ipairs(world_fight_city[id].NearCity)do local owner=v.owners[tostring(nextID)]
   if owner and owner>0 and owner~=v.camp then candidates[#candidates+1]={id=id,owner=owner};break end
  end
 end end
 if #candidates>0 then local c=candidates[random(v,#candidates)];v.owners[tostring(c.id)]=c.owner;return c.id end
end
function W.fight(O,key,ticket)
 local v=mode(O,key)
 if v.last and v.last.ticket==ticket then return copy(v.last)end
 return tx(O,key,function(v)
  local pending=assert(v.pending,'请重新选择对手')
  assert(uint(ticket)and ticket==pending.ticket and pending.round==v.round and pending.revision==v.revision,'本场对手已改变，请重新出战')
  assert(key=='putian'or identity(team(O,v))==pending.teamKey,'阵容已改变，请重新选择对手')
  local battle,won;local matches
  if R.isTournament(key)then
   local teams=key=='putian'and copy(v.registrationTeams)or W.challengeTeams(O,v);if key~='putian'then W.validateChallengeTeams(O,teams,true)end
   assert(pending.teams and pending.opponents,'旧版未完成的对战需要重新匹配')
   for n=1,3 do assert(identity(teams[n])==identity(pending.teams[n]),'阵容已改变，请重新选择对手')end
   matches={};local wins,losses=0,0;local tied=false
   for n=1,3 do
    local b,w=A.battle(O,pending.opponents[n],ticket+n,teams[n]);matches[#matches+1]=b
    if b.challengeTie then tied=true;break elseif w then wins=wins+1 else losses=losses+1 end
    if wins>=2 or losses>=2 then break end
   end
   won=not tied and wins>=2 and losses<2;battle=matches[1]
  elseif pending.relay then
   local survivors;battle,won,matches,survivors=require('offline/GuildRelay').fight(O,pending.relay,ticket);v.guildSurvivors=survivors
  else battle,won=A.battle(O,pending.opponent,ticket,pending.team)end
  v.battles=v.battles+1
  if won then v.wins=v.wins+1;v.streak=v.streak+1 else v.losses=v.losses+1;v.streak=0 end
  v.bestStreak=math.max(v.bestStreak,v.streak)
  local awards=R.rewards(key,pending.target,won,v.streak);grant(O,awards)
  local score=won and (key=='camp'and R.streak(key,v.streak)or R.target(key,pending.target).tier*10)or 0
  v.score=v.score+score;assert(uint(v.score)and uint(v.battles),'活动战累计计数超出范围')
  local rival=key=='camp'and(3-v.camp)or(key=='world'and(v.owners[tostring(pending.target)]or 0)or(pending.target%5+1))
  if rival==0 then rival=(v.camp%3)+1 end
  if not won and not R.isTournament(key) then v.rivals[tostring(rival)]=(v.rivals[tostring(rival)]or 0)+R.target(key,pending.target).tier*10 end

  if key~='camp'and won then v.owners[tostring(pending.target)]=v.camp end
  if key=='world' then
   local activity=v.worldActivity or {moves=0,seconds=0}
   v.worldActivity=activity
   activity.seconds=worldActivity(v,T.now(O)).seconds
   activity.started=nil
   activity.city=won and pending.target or v.camp*1000+1
   activity.fought=true
  end
  local retaken=key=='world'and v.battles%3==0 and retaliation(v)or nil
  if retaken and v.worldActivity.city==retaken then v.worldActivity.city=v.camp*1000+1 end
  local record={ticket=ticket,mode=key,returnMode='war',round=v.round,target=pending.target,name=pending.opponent.name,
   won=won,reward=0,ratingBefore=0,rating=0,time=T.now(O),awards=copy(awards),score=score,
   streak=v.streak,retaken=retaken,battle=battle,matches=matches,playerName=O.state.role.name or '我方',selfReport=true}
  if R.isTournament(key)then
   require('offline/ChallengeBracket').resolve(O,v,record)
   if key=='putian'then local P=require('offline/PutianCompetition');P.placement(v,record,pending.target);local award=P.settle(O,v);if award then record.awards[#record.awards+1]=copy(award)end end
   v.challengeReplays=v.challengeReplays or {};table.insert(v.challengeReplays,1,record)
   while #v.challengeReplays>20 do table.remove(v.challengeReplays)end
  end
  if R.mode(key).guild and matches then
   v.relayReplays=v.relayReplays or {};table.insert(v.relayReplays,1,record);while #v.relayReplays>5 do table.remove(v.relayReplays)end
  end
  local report={};for k,x in pairs(record)do if k~='battle' and k~='matches'then report[k]=copy(x)end end
  table.insert(v.reports,1,report);while #v.reports>20 do table.remove(v.reports)end
  v.last=record;v.pending=nil;v.revision=v.revision+1
  return record
 end,true)
end
-- The activity button commits one result. The separate prepare API still
-- persists a ticket for callers that intentionally prepare and fight later.
function W.play(O,key,id)
 local before=O.state
 local ok,result=xpcall(function()
  local pending=W.prepare(O,key,id,true)
  return W.fight(O,key,pending.ticket)
 end,debug.traceback)
 if not ok then O.state=before;error(result)end
 return result
end
function W.playChallenge(O,id,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 return W.play(O,key,id)
end
local function cheerReward(O,v)
 if v.ended and v.cheer and not v.cheerReceipt then
  local putian=v.competition=='putian'
  local amount=v.bracket.champion==v.cheer and(putian and 100 or 300)or(putian and 20 or 200)
  E.point(O.state,card_cs_pb.POINTS_GUILDFIGHT,amount);v.cheerReceipt={target=v.cheer,num=amount,round=v.round}
 end
end
function W.ensureChallenge(O,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 local v=mode(O,key);if v.bracket then return true end
 return tx(O,key,function(v)require('offline/ChallengeBracket').ensure(O,v);v.revision=v.revision+1;v.pending=nil;return true end)
end
function W.spectateChallenge(O,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 return tx(O,key,function(v)
  assert(not v.enrolled or v.ended or v.champion or v.eliminated,'本届比赛尚未结束')
  if v.enrolled then v.round=v.round+1 end
  v.enrolled=true;v.pending=nil;v.score=0;v.rivals={};v.revision=v.revision+1
  require('offline/ChallengeBracket').init(O,v,true);return true
 end)
end
function W.cheerChallenge(O,id,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 return tx(O,key,function(v)
  require('offline/ChallengeBracket').cheer(v,id);v.revision=v.revision+1;v.pending=nil;return true
 end)
end
function W.advanceChallenge(O,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 return tx(O,key,function(v)
  local C=require('offline/ChallengeBracket');C.ensure(O,v)
  assert(not v.ended,'本届擂台已结束');assert(not C.opponentID(v),'请先完成自己的本轮对战')
  C.resolve(O,v);if key=='putian'then require('offline/PutianCompetition').settle(O,v)end;cheerReward(O,v);v.revision=v.revision+1;v.pending=nil
  return {ended=v.ended,cheerReceipt=copy(v.cheerReceipt),rankReceipt=copy(v.putianRankReceipt)}
 end,true)
end
function W.replay(O,key,ticket)
 local v=mode(O,key);local list=R.isTournament(key) and v.challengeReplays or v.relayReplays
 for _,r in ipairs(list or {})do if r.ticket==ticket then return copy(r)end end
 if v.last and v.last.ticket==ticket then return copy(v.last)end
end
function W.challengeReplay(O,ticket,key)
 key=key or 'challenge';assert(R.isTournament(key),'擂台类型无效')
 local v=mode(O,key)
 for _,r in ipairs(v.challengeReplays or {})do if r.ticket==ticket then return copy(r)end end
 if v.last and v.last.ticket==ticket then return copy(v.last)end
end
function W.last(O,key)
 local v=mode(O,key);return v.last and copy(v.last)
end
function W.rank(O,key)
 local v=mode(O,key);local list={}
 local guild=O.state.localGuild and O.state.localGuild.name or '单机西游帮'
 local names=R.isTournament(key)and R.challengeNames or key=='world'and {'仙族','魔族','人族'}or(key=='camp'and{'青龙阵营','白虎阵营'}or{'紫霄帮','碧游帮','凌霄帮','灵山帮','蓬莱帮'})
 if R.isTournament(key) and v.bracket and v.bracket.spectator then
  for i=1,32 do list[#list+1]={name=v.bracket.entrants[tostring(i)].name,score=v.rivals[tostring(i)]or 0}end
 elseif R.mode(key).guild or R.isTournament(key)then
  list[#list+1]={name=R.isTournament(key)and(O.state.role.name or '我方')or guild,score=v.score,self=true}
  for i,name in ipairs(names)do list[#list+1]={name=name,score=v.rivals[tostring(i)]or 0}end
 else
  for i,name in ipairs(names)do
   local score=i==v.camp and v.score or(v.rivals[tostring(i)]or 0)
   if key=='world'then score=0;for id,owner in pairs(v.owners)do if owner==i then score=score+(world_fight_city[tonumber(id)].CityType+1)*10 end end end
   list[#list+1]={name=name,score=score,self=i==v.camp}
  end
 end
 table.sort(list,function(a,b)if a.score==b.score then if a.self~=b.self then return a.self==true end;return a.name<b.name end;return a.score>b.score end)
 return list
end
function W.openBoxes(O,revision,count)
 local v=mode(O,'camp')
 if v.boxReceipt and v.boxReceipt.revision==revision then return copy(v.boxReceipt)end
 return tx(O,'camp',function(v)
  assert(v.revision==revision,'宝箱状态已更新，请重新查看')
  assert(count==1 or count==10,'每次可打开1或10个宝箱')
  local balance=E.points(O.state,card_cs_pb.POINTS_BOX_ZYZ)
  local n=math.min(count,balance);assert(n>0,'没有阵营战符文宝箱')
  local pools=require('offline/RuneRecruit').pool();local amounts={}
  E.point(O.state,card_cs_pb.POINTS_BOX_ZYZ,-n)
  for i=1,n do
   v.boxDraws=v.boxDraws+1;assert(uint(v.boxDraws),'开箱计数超出范围')
   local special=v.boxDraws%450==0 or random(v,10000)<=100
   local pool=special and pools.special or pools.ordinary
   local id=pool[random(v,#pool)];E.score(O.state,id,1);amounts[id]=(amounts[id]or 0)+1
  end
  local awards={};for id,num in pairs(amounts)do awards[#awards+1]={kind='score',id=id,num=num}end
  table.sort(awards,function(a,b)return a.id<b.id end)
  v.boxReceipt={revision=revision,count=n,awards=awards};v.revision=v.revision+1;v.pending=nil
  return v.boxReceipt
 end,true)
end
W.rules=R
return W
