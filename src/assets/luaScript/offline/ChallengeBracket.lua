-- Manual, persistent tournament bracket. Every NPC pairing uses the real battle engine.
local C={version=1};local A=require('offline/LocalArena');local B=require('offline/BattlePower')
local T=require('offline/Tasks');local R=require('offline/LocalWarRules');local Work=require('offline/TrustWork')
local function copy(x)
 if type(x)~='table'then return x end
 local out={};for k,v in pairs(x)do Work.check('challenge-copy');out[k]=type(v)=='table'and copy(v)or v end
 return out
end
local botCacheSource,botCache,botCacheCount=nil,{},0
local function bot(O,v,id,cache)
 if v.competition=='putian'then return require('offline/PutianCompetition').bot(O,v,id)end
 if cache[id]then return cache[id]end
 local d=assert(v.bracket.entrants[tostring(id)],'参赛者不存在')
 local source=require('offline/MaxBot').state(O)
 if botCacheSource~=source then botCacheSource=source;botCache={};botCacheCount=0 end
 local cacheKey=tostring(id)..':'..tostring(d.seed)
 if botCache[cacheKey]then cache[id]=botCache[cacheKey];return cache[id]end
 local state={};for k,x in pairs(source)do state[k]=x end
 state.cards={};local teams,opponents,used={},{},{};local total=0
 for n=1,3 do
  local op,lineup=A.opponent(O,(id+n*7-2)%30+1,d.seed+n,nil,used,true)
  for _,ch in ipairs(op.formationCharacters)do used[ch]=true end
  for _,c in ipairs(lineup.cards)do state.cards[#state.cards+1]=c end
  teams[n]={members=lineup.members,leader=lineup.leader};opponents[n]=op;total=total+op.teamPower
 end
 local proxy={state=state};function proxy.find(inst)for _,c in ipairs(state.cards)do if c.instID==inst then return c end end end
 cache[id]={owner=proxy,teams=teams,opponents=opponents,power=total}
 if botCacheCount>=64 then botCache={};botCacheCount=0 end
 botCache[cacheKey]=cache[id];botCacheCount=botCacheCount+1
 return cache[id]
end
function C.init(O,v,spectator)
 local bracket={version=C.version,entrants={},rounds={},results={},stage=1,spectator=not not spectator}
 local ids={};if not spectator then ids[1]=0;bracket.entrants['0']={name=O.state.role.name or '我方',self=true}end
 local count=spectator and 32 or 31
 for id=1,count do ids[#ids+1]=id;bracket.entrants[tostring(id)]={name=R.challengeNames[id] or '赤霄',seed=(v.seed+v.round*7919+id*104729)%2147483646+1}end
 local seed=(v.seed+v.round*97)%2147483646+1
 for i=#ids,2,-1 do seed=seed*48271%2147483647;local j=seed%i+1;ids[i],ids[j]=ids[j],ids[i]end
 bracket.rounds[1]=ids;v.bracket=bracket;v.stage=1;v.champion=false;v.eliminated=false;v.ended=false;v.cheer=nil;v.cheerReceipt=nil
 if v.competition=='putian'then require('offline/PutianCompetition').freeze(O,v)end
 return bracket
end
function C.opponentID(v)
 local b=assert(v.bracket,'请先开始本届擂台');local ids=b.rounds[b.stage]or{}
 for i=1,#ids,2 do if ids[i]==0 then return ids[i+1]elseif ids[i+1]==0 then return ids[i]end end
end
function C.power(O,v,id)
 if v.competition=='putian'then return require('offline/PutianCompetition').bot(O,v,id).power end
 local d=assert(v.bracket.entrants[tostring(id)]);local source=require('offline/MaxBot').state(O)
 local used={};local total=0
 for n=1,3 do
  local pool={};for _,c in ipairs(source.cards)do if A.botEligible(c) and not used[c.resID%1000]then pool[#pool+1]=c end end
  table.sort(pool,function(a,b)return a.instID<b.instID end)
  local lineup=require('offline/ArenaBotTeams').build(pool,d.seed+n,(id+n*7-2)%30+1)
  local state={};for k,x in pairs(source)do state[k]=x end;state.cards=lineup.cards
  total=total+B.calculate(state,lineup.members,lineup.leader)
  for _,c in ipairs(lineup.cards)do used[c.resID%1000]=true end
 end
 return total
end
function C.player(O,v,teams)
 if v.competition=='putian'then return require('offline/PutianCompetition').player(O,v)end
 local id=C.opponentID(v);assert(id and id>0,'本轮没有玩家对战')
 local data=bot(O,v,id,{});local power=0
 for _,t in ipairs(teams)do power=power+B.calculate(O.state,t.members,t.leader)end
 local ops=copy(data.opponents)
 for n,op in ipairs(ops)do op.challengeRules=true;op.firstCamp=((power>=data.power)==(n~=2))and 0 or 1 end
 return ops,v.bracket.entrants[tostring(id)].name,id
end
local function series(owner,teams,opponents,ticket,firstPower,secondPower)
 local matches={};local wins,losses=0,0;local draw=false
 for n=1,3 do
  local op=opponents[n];if owner.putianSnapshots then op.selfSnapshot=owner.putianSnapshots[n]end;op.challengeRules=true;if op.putian then op.firstCamp=require('offline/PutianCompetition').firstCamp(firstPower,secondPower,op.selfSnapshot.bp,op.snapshot.bp,n,ticket+n)else op.firstCamp=((firstPower>=secondPower)==(n~=2))and 0 or 1 end
  local battle,won=A.battle(owner,op,ticket+n,teams[n]);matches[#matches+1]=battle
  if battle.challengeTie then draw=true;break elseif won then wins=wins+1 else losses=losses+1 end
  if wins>=2 or losses>=2 then break end
 end
 return not draw and wins>=2,draw,matches
end
function C.resolve(O,v,playerRecord,legacyWinner)
 local b=assert(v.bracket);assert(not v.ended,'本届擂台已结束');local stage=b.stage;local ids=assert(b.rounds[stage]);local winners,results,cache={},{},{}
 for i=1,#ids,2 do
  Work.check('challenge-pair',true)
  local a,z=ids[i],ids[i+1];local winner,draw,won,matches
  if not z then winner=a
  elseif a==0 or z==0 then
   if legacyWinner then winner=0
   else
    assert(playerRecord,'请先完成自己的本轮比赛');local opponent=a==0 and z or a
    won=playerRecord.won;matches=playerRecord.matches;draw=matches and matches[#matches].challengeTie or false
    winner=not draw and (won and 0 or opponent)or nil
   end
  else
   local left,right=bot(O,v,a,cache),bot(O,v,z,cache)
   local root=O.state.localWar;root.serial=root.serial+1;assert(root.serial<=4294967295,'战斗编号超出范围')
   local ticket=root.serial
   won,draw,matches=series(left.owner,left.teams,copy(right.opponents),ticket,left.power,right.power)
   winner=not draw and (won and a or z)or nil
   local record={ticket=ticket,mode=v.competition or 'challenge',returnMode='war',round=v.round,target=stage,
    playerName=b.entrants[tostring(a)].name,name=b.entrants[tostring(z)].name,selfReport=false,
    won=won,reward=0,ratingBefore=0,rating=0,time=T.now(O),awards={},score=0,streak=0,battle=matches[1],matches=matches}
   v.challengeReplays=v.challengeReplays or {};table.insert(v.challengeReplays,1,record);while #v.challengeReplays>20 do table.remove(v.challengeReplays)end
   local report={};for k,x in pairs(record)do if k~='battle'and k~='matches'then report[k]=copy(x)end end
   table.insert(v.reports,1,report);while #v.reports>20 do table.remove(v.reports)end
  end
  results[#results+1]={left=a,right=z,winner=winner,draw=not not draw}
  if winner~=nil then winners[#winners+1]=winner;if winner>0 and not legacyWinner then v.rivals[tostring(winner)]=(v.rivals[tostring(winner)]or 0)+stage*10 end end
 end
 b.results[stage]=results;b.rounds[stage+1]=winners;b.stage=stage+1
 v.stage=math.min(5,b.stage)
 local alive=false;for _,id in ipairs(winners)do if id==0 then alive=true end end
 v.eliminated=not b.spectator and not alive
 if stage>=5 or #winners<=1 then
  b.champion=winners[1];v.ended=true;v.champion=b.champion==0
 end
 return winners
end
function C.ensure(O,v)
 if v.bracket then assert(v.bracket.version==C.version,'擂台赛程版本无法确认');return end
 local stage=v.stage or 1;local champion=v.champion;local eliminated=v.eliminated
 C.init(O,v,false)
 -- Existing wins are preserved; only the other bracket pairings are resolved here.
 for n=1,(champion and 5 or stage-1)do if not v.ended then C.resolve(O,v,nil,true)end end
 if eliminated and not v.ended then C.resolve(O,v,v.last or {won=false})end
end
function C.cheer(v,id)
 local b=assert(v.bracket,'请先进入观战');assert(b.spectator,'本届32强参赛者不能助威，请在报名界面选择观战')
 assert(b.stage==3 and not v.ended,'请在八强产生后、八强赛开战前助威')
 local valid=false;for _,x in ipairs(b.rounds[3]or{})do if x==id then valid=true end end
 assert(valid,'助威对象不是本届八强');assert(not v.cheer or v.cheer==id,'每届只能为一名八强选手助威')
 v.cheer=id;return true
end
return C
