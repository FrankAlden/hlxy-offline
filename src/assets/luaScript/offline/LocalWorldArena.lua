-- Offline five-roster competition. Independent ratings and once-only series receipts.
local W={};local A=require('offline/LocalArena');local T=require('offline/Tasks')
local function clone(t)
 if type(t)~='table'then return t end
 local out={};for k,v in pairs(t)do require('offline/TrustWork').check('world-copy');out[k]=type(v)=='table'and clone(v)or v end
 return out
end
local function eligible(O,id)
 local c=O.find(id);local h=c and card_hero_desc[c.resID]
 assert(h and(h.Type==1 or h.Type==2),'卡牌不在背包或不能参加竞技场');return c
end
function W.validate(O,teams)
 assert(type(teams)=='table'and #teams==5,'唯吾独尊需要五套阵容')
 local used={}
 for _,team in ipairs(teams)do
  require('offline/DeploymentUnique').validate(O,team.members)
  assert(type(team.members)=='table'and #team.members>=1 and #team.members<=5,'每队需要1至5名角色')
  local positions={};local leader=false
  for _,m in ipairs(team.members)do local c=eligible(O,m.instID)
   assert(not used[m.instID],'同一张卡不能重复进入五队');used[m.instID]=true
   assert(type(m.arrayPos)=='number'and m.arrayPos%1==0 and m.arrayPos>=1 and m.arrayPos<=6 and not positions[m.arrayPos],'站位重复或无效')
   positions[m.arrayPos]=true
   if m.instID==team.leader then leader=true end
  end
  assert(leader,'每队必须设置有效队长')
 end
end
local function init(s)
 s.localWorldArena=s.localWorldArena or {version=1,rating=1000,serial=0,wins=0,losses=0,reports={},teams={}}
 local a=s.localWorldArena
 assert(a.version==1 and type(a.reports)=='table'and type(a.teams)=='table','唯吾独尊存档无效')
 return a
end
local function tx(O,fn,withRewards)
 local work=require('offline/TrustWork')
 assert(not work.busy()or work.running(),'托管正在结算，请稍后再试')
 local old=O.state;O.state=A.snapshot(old,'localWorldArena',withRewards)
 local ok,value=xpcall(function()local v=fn(init(O.state));O.save(nil,old);return v end,debug.traceback)
 if not ok then O.state=old;error(value)end;return value
end
function W.init(O)
 local a=O.state.localWorldArena
 if not a or a.attackPresetVersion~=1 then
  tx(O,function(current)
   local teams=require('offline/LocalWorldRoster').build(O)
   W.validate(O,teams);current.teams=teams;current.attackPresetVersion=1
   current.attackSaved=true;current.pending=nil;return true
  end)
 end
end
function W.profile(O)
 W.init(O)
 return clone(init(O.state))
end
-- Screen metadata must not copy the potentially large last battle/series.
function W.view(O)
 W.init(O)
 local a=init(O.state)
 local v={};for k,x in pairs(a)do if k~='last'and k~='pending'then v[k]=clone(x)end end
 return v
end
function W.autoTeams(O)
 return tx(O,function(a)
  local teams=require('offline/LocalWorldRoster').build(O)
  W.validate(O,teams);a.teams=teams;a.pending=nil;a.attackPresetVersion=1;a.attackSaved=true;return clone(teams)
 end)
end
function W.setTeams(O,teams)
 W.validate(O,teams)
 return tx(O,function(a)
  a.teams=clone(teams);for _,team in ipairs(a.teams)do team.recommendedBP=nil end
  a.pending=nil;a.attackPresetVersion=1;a.attackSaved=true;return true
 end)
end
function W.match(O,index)
 return tx(O,function(a)
  W.validate(O,a.teams);a.serial=a.serial+1
  index=index or math.max(1,math.min(30,math.floor((a.rating-800)/60)+(a.serial%3)-1))
  local opponents=require('offline/TrumpEffectCatalog').withStatic(function()
   local result={}
   for i,team in ipairs(a.teams)do
    result[i]=A.opponent(O,index,a.serial*5+i+1,team)
    require('offline/TrustWork').check('world-arena-opponent',true)
   end
   return result
  end)
  a.pending={ticket=a.serial,name='天宫五队宗师'..index,rating=800+index*60,opponents=opponents,index=index,botVersion=A.botVersion}
  return clone(a.pending)
 end)
end
function W.remaining(O)
 local a=init(O.state);local day=T.day(T.now(O));local q=a.quota
 return q and q.day==day and math.max(0,999-q.used)or 999
end
function W.challenge(O,ticket,teams)
 local a=init(O.state);if a.last and a.last.ticket==ticket then return clone(a.last)end
 local result=tx(O,function(current)
  local pending=assert(current.pending,'请先匹配五队人机')
  assert(pending.ticket==ticket,'匹配已刷新，请重新挑战')
  if teams then current.teams=clone(teams)end
  W.validate(O,current.teams)
  assert(W.remaining(O)>0,'今日唯吾独尊999次已用完')
  local rounds,win,loss={},0,0
  for i=1,5 do
   local battle,won=A.battle(O,pending.opponents[i],ticket*5+i,current.teams[i])
   rounds[#rounds+1]={name=pending.name..' 第'..i..'队',battle=battle,won=won,team=i}
   if won then win=win+1 else loss=loss+1 end
   if win==3 or loss==3 then break end
  end
  local won=win==3;local before=current.rating
  local expected=1/(1+10^((pending.rating-before)/400))
  local delta=math.floor(32*((won and 1 or 0)-expected)+0.5)
  delta=won and math.max(1,delta)or math.min(-1,delta)
  current.rating=math.max(0,before+delta)
  if won then current.wins=current.wins+1 else current.losses=current.losses+1 end
  local reward=won and 30000 or 5000
  require('offline/FeatureEconomy').money(O.state,'by',reward)
  local record={ticket=ticket,name=pending.name,won=won,score=win..':'..loss,ratingBefore=before,rating=current.rating,reward=reward,time=os.time(),targetRating=pending.rating,botIndex=pending.index,roundWins={}}
  for i,r in ipairs(rounds)do record.roundWins[i]=r.won end
  table.insert(current.reports,1,clone(record));while #current.reports>30 do table.remove(current.reports)end
  local day=T.day(T.now(O));local q=current.quota
  if not q or q.day~=day then q={day=day,used=0};current.quota=q end
  q.used=q.used+1
  record.rounds=rounds;current.last=clone(record);current.pending=nil;return record
 end,true)
 if O.propertyMessages and O.emit then
  for _,m in ipairs(O.propertyMessages(O.state.role))do O.emit(m)end;if O.schedule then O.schedule()end
 end
 return result
end
function W.rank(O)
 local a=W.view(O);local list={}
 for i=1,30 do list[#list+1]={name='天宫五队宗师'..i,rating=800+i*60,bot=true}end
 list[#list+1]={name=O.state.role.name or '我',rating=a.rating,bot=false}
 table.sort(list,function(x,y)if x.rating==y.rating then return not x.bot and y.bot end;return x.rating>y.rating end)
 return list
end
return W
