-- Compatibility bridge: original CCBI screens and selection workflows, local opponents.
-- No custom layer/button/card renderer is created here.
local N={};local A=require('offline/LocalArena');local W=require('offline/LocalWorldArena')
local T=require('offline/Tasks');local B=require('offline/BattlePower')
local Work=require('offline/TrustWork');local Queue=require('offline/ArenaEntryQueue')
local installed,worldInstalled;local loaded={};local bpCache={}
local rankState,arenaLogs,worldLogs,matching
local function offline()return Offline and not Offline.online end
local function clone(v)return T.clone(v)end
local function wrap(t,k,fn)
 local old=assert(t[k],k)
 t[k]=function(...)if offline()then return fn(...)end;return old(...)end
end
local function guard(fn)
 local ok,v=xpcall(fn,debug.traceback)
 if not ok then messagebox:create1('本地竞技场',tostring(v):match('^[^\n]+'));return false end
 return v==nil and true or v
end
local function defer(fn)
 SchedulerCom:scheduleScriptFunc(function(_,id)
  SchedulerCom:unscheduleScriptEntry(id);guard(fn)
 end,0,false);return true
end
local function gid(world,index)return {high=world and 900097 or 900096,low=index}end
local function bot(g)return g and(g.high==900096 or g.high==900097)end
local function key(g)return g.high..'-'..g.low end
-- A protocol GID contains listeners/descriptor internals: never deep-clone it.
local function copyGid(g)return {high=g.high,low=g.low}end
local function put(p)
 PlayerInfo.playerInfos[key(p.gid)]=p;PlayerInfo.playerCacheTimes[key(p.gid)]=GetServerTime()
end
local function teamFromArray(a)
 local t={leader=a.leaderInstID,members={}}
 for i=1,6 do local id=a.data[i]
  if id and id~=INVALID_CARD_INST_ID then t.members[#t.members+1]={instID=id,arrayPos=i}end
 end;return t
end
local function teamFromObject(t)
 local a={leader=t.teammemberList[t.teamleaderPos],members={}}
 for i=1,6 do local id=t.teammemberList[i]
  if id and id~=INVALID_CARD_INST_ID then a.members[#a.members+1]={instID=id,arrayPos=i}end
 end;return a
end
local function apply(id,t)
 local a=FightArrayMgr:GetArray(id)
 a:InitBySvrTeam({leaderInstID=t.leader,members=clone(t.members)})
end
local function persist(fn,world)
 assert(not Work.busy()or Work.running(),'比赛正在计算，请稍后修改阵容')
 local old=Offline.state;local candidate=old
 if world~=true then candidate=A.snapshot(candidate,'localArena')end
 if world~=false then candidate=A.snapshot(candidate,'localWorldArena')end
 Offline.state=candidate
 local ok,err=xpcall(function()fn(candidate);Offline.save(nil,old)end,debug.traceback)
 if not ok then Offline.state=old;error(err)end
end
local function selfInfo()
 local g=CardRole.roleData.gid
 local p=PlayerInfo.playerInfos[key(g)]
 if not p then p={gid=copyGid(g),openid='',guild={name=''},world=1,buff={buffs={}},team={}}end
 p.name=Offline.state.role.name;p.level=Offline.state.role.level;p.bp=Offline.state.role.bp or 0
 p.vipLevel=Offline.state.role.vipLevel or 0
 if p.pvp==nil then p.pvp={}end
 p.pvp.rank=(Offline.state.localArena and Offline.state.localArena.rating or 1000)*100
 p.pvp.groupRank=p.pvp.rank;p.pvp.atkwin=Offline.state.localArena and Offline.state.localArena.wins or 0;p.pvp.defwin=0
 if p.clusterPvp==nil then p.clusterPvp={}end
 p.clusterPvp.score=(Offline.state.localWorldArena and Offline.state.localWorldArena.rating or 1000)*100
 p.clusterPvp.atkwin=Offline.state.localWorldArena and Offline.state.localWorldArena.wins or 0
 p.clusterPvp.defwin=0;p.clusterPvp.lastSeasonAtkWin=0;p.clusterPvp.lastSeasonDefWin=0
 put(p);return p
end
local function opponent(world,index,pending)
 local own=PlayerInfo.playerInfos[key(CardRole.roleData.gid)]
 local p={gid=gid(world,index),openid='',name=(world and '天宫五队宗师'or '天宫试炼者')..index,
  level=Offline.state.role.level,world=own and own.world or 1,vipLevel=0,guild={name=''},buff={buffs={}},team={},
  bp=math.floor((Offline.state.role.bp or 0)*(0.95+(index-1)*0.10/29)),pvp={rank=(800+index*60)*100,groupRank=(800+index*60)*100,atkwin=0,defwin=0},
  clusterPvp={score=(800+index*60)*100,atkwin=0,defwin=0,lastSeasonAtkWin=0,lastSeasonDefWin=0}}
 local enemies=pending and(world and pending.opponents[1].enemies or pending.enemies)
 if pending and not world and pending.formationName then p.name=p.name..' · '..pending.formationName end
 if enemies then for _,u in ipairs(enemies)do
  local c=Offline.find(u.instID);p.team[#p.team+1]={resID=u.resid,level=c and c.level or 120}
 end end
 put(p);return p
end
local function logs(world,reports)
 local list={}
 for _,r in ipairs(reports)do
  local index=r.botIndex or tonumber(r.name:match('(%d+)$'))or 1
  local p=opponent(world,index)
  local v={gid=copyGid(p.gid),name=p.name,time=r.time or 1,win=r.won and 1 or 0,star=r.won and 3 or 0,
   targetRank=(r.targetRating or p.pvp.rank/100)*100,rankChg=(r.rating-r.ratingBefore)*100,
   targetScore=(r.targetRating or p.pvp.rank/100)*100,scoreChg=(r.rating-r.ratingBefore)*100,
   vedioGID={high=world and 900097 or 900096,low=r.ticket},winList={},localTicket=r.ticket}
  for i,won in ipairs(r.roundWins or {})do v.winList[i]=copyGid(won and CardRole.roleData.gid or p.gid)end
  list[#list+1]=v
 end;return list
end
local function syncPVP()
 PVPSystem.pvpHonour=require('offline/FeatureEconomy').points(Offline.state,card_cs_pb.POINTS_PVP)
 local a=Offline.state.localArena;local score=a.rating*100
 PVPSystem.pvpScore=score;PVPSystem.pvpFirstGrouped=false
 local d=PVPSystem:GetPVPMatchParamDesc(score)
 PVPSystem.pvpGroupInfo={groupid=d and d.ID or 1,enterRank=score,endTime=0}
 -- Resource tables use their numeric array index as group ID.
 for i,v in ipairs(card_pvp_match_paramdesc)do if v==d then PVPSystem.pvpGroupInfo.groupid=i;break end end
 local own=selfInfo()
 if not rankState or rankState.score~=score or rankState.level~=own.level or rankState.bp~=own.bp
  or rankState.group~=PVPRankSystem.GroupRank or rankState.gid~=key(own.gid) then
  PVPRankSystem:Init()
  local ranks={}
  for i=1,30 do ranks[#ranks+1]={gid=opponent(false,i).gid}end
  ranks[#ranks+1]={gid=copyGid(own.gid)}
  PVPRankSystem.GroupRank.RankList=clone(ranks);PVPRankSystem.AllRank.RankList=clone(ranks)
  PVPRankSystem.GroupRank:Sort();PVPRankSystem.AllRank:Sort()
  rankState={group=PVPRankSystem.GroupRank,score=score,level=own.level,bp=own.bp,gid=key(own.gid)}
 end
 if not arenaLogs or arenaLogs.source~=a.reports or not PVPLogSystem.AtkLog
  or arenaLogs.list~=PVPLogSystem.AtkLog.LogList then
  PVPLogSystem:Init({atkRecord={},defRecord={}})
  local list=logs(false,a.reports)
  PVPLogSystem.AtkLog.LogList=list;arenaLogs={source=a.reports,list=list}
 end
end
local function syncWorld()
 local a=Offline.state.localWorldArena;selfInfo()
 if not worldLogs or worldLogs.source~=a.reports or worldLogs.list~=WorldPVPLogic.atkRecordList then
  local list=logs(true,a.reports)
  WorldPVPLogic.atkRecordList=list;WorldPVPLogic.defRecordList={}
  worldLogs={source=a.reports,list=list}
 end
 WorldPVPLogic.leaderInfos={list={}};WorldPVPLogic.endTime=0
 WorldPVPLogic.defArrays={list={}}
 for _,t in ipairs(a.defTeams or a.teams)do
  WorldPVPLogic.defArrays.list[#WorldPVPLogic.defArrays.list+1]={leaderInstID=t.leader,members=clone(t.members)}
 end
end
local function worldTeams(kind)
 local ts={};for i=1,5 do ts[i]=teamFromArray(FightArrayMgr:GetArray(WorldPVPArrayLogic.arrayIDList[kind][i]))end
 return ts
end
local function initWorld(kind)
 WorldPVPArrayLogic.arrayType=kind;WorldPVPArrayLogic.iArrayMax=5
 if loaded[kind]then return end
 local a=Offline.state.localWorldArena;local teams=kind==TeamArrayType.WorldPVP_ATK and a.teams or(a.defTeams or a.teams)
 require('offline/TrumpEffectCatalog').withStatic(function()
  for i,t in ipairs(teams)do apply(WorldPVPArrayLogic.arrayIDList[kind][i],t)end
 end)
 loaded[kind]=true
end
local function play(r)
 require('offline/LocalArenaUI').play(r,function()return true end,nil)
end
function N.fight()
 N.prepare(false)
 local result=guard(function()
  assert(not require('offline/LocalArenaUI').busy(),'战斗资源正在准备，请稍后')
  local a=Offline.state.localArena;local pending=assert(a.pending,'请重新匹配人机')
  local t=teamFromArray(FightArrayMgr:GetArray(TeamArrayType.PVP_ATK))
  local r=A.challenge(Offline,pending.ticket,t);syncPVP();play(r)
 end)
 Fightsystem.bSendFightMsg=false;return result
end
function N.finishFight(record)
 syncPVP();play(record);Fightsystem.bSendFightMsg=false
end
function N.syncAfterStream()syncPVP();Fightsystem.bSendFightMsg=false end
local function worldFight()
 if Work.busy() or N.matching(true)then return false end
 return guard(function()
  assert(not require('offline/LocalArenaUI').busy(),'战斗资源正在准备，请稍后')
  local pending=assert(Offline.state.localWorldArena.pending,'请重新匹配人机')
  local ts=worldTeams(TeamArrayType.WorldPVP_ATK)
  local scene=g_runscenename
  return Work.start(Offline,{},function()W.challenge(Offline,pending.ticket,ts)end,function(ok,err,cancelled)
   Fightsystem.bSendFightMsg=false
   if g_runscenename~=scene or cancelled then return end
   if not ok then messagebox:create1('本地唯吾独尊',tostring(err));return end
   syncWorld();WorldPVPLogic.matchInfo=nil
   WorldPVPFightUI.showUI(WorldPVPLogic.atkRecordList[1])
  end)
 end)
end
function N.matching(world)
 return matching~=nil and matching.world==world
end
local function updateMatchControls(world)
 if world then
  if WorldPVPMatchUI then WorldPVPMatchUI.updateLocalMatchState()end
 elseif PVPMatchLayer then PVPMatchLayer.updateLocalMatchState()end
end
function N.cancelMatch(world)
 if not N.matching(world)then return end
 if matching.running then Work.cancel()else Queue.cancel('local-match')end
 matching=nil
end
local function startMatch(world,change)
 if Work.busy() or matching then return false end
 local scene=world and g_runscenename or g_tagPVPMatchLayer
 local request={world=world};matching=request
 local function done(ok,err,cancelled)
  if matching~=request then return end
  matching=nil
  if g_runscenename~=scene or cancelled then return end
  if ok then
   if world then
    local pending=Offline.state.localWorldArena.pending;local p=opponent(true,pending.index,pending)
    WorldPVPLogic.matchInfo={gid=p.gid,world=p.world,name=p.name,level=p.level,bp=p.bp*5,
     score=p.clusterPvp.score,maxScore=3200,failMaxScore=3200}
    WorldPVPLogic:rspPVPMatch()
   else
    local pending=Offline.state.localArena.pending;local p=opponent(false,pending.index,pending)
    PVPSystem:RspMatch({gid=p.gid,name=p.name,level=p.level,bp=p.bp,rank=p.pvp.rank,
     groupRank=p.pvp.groupRank,maxRank=3200,failMaxScore=3200,team=p.team})
   end
  else messagebox:create1(world and '唯吾独尊' or '竞技场',tostring(err):match('^[^\n]+'))end
  updateMatchControls(world)
 end
 local function launch()
  request.running=Work.start(Offline,{},function()
   if world then W.match(Offline)else A.match(Offline)end
  end,done)
  if not request.running then matching=nil end
  return request.running
 end
 if Offline.scheduled or #Offline.pending>0 then
  if change==1 then matching=nil;return false end
  if not Queue.wait('local-match',scene,launch,function()if matching==request then matching=nil end end)then
   matching=nil;return false
  end
 elseif not launch()then return false end
 if not world and change~=1 then PVPSystem.matchInfo=nil end
 updateMatchControls(world)
 return true
end
local function installWorld()
 if worldInstalled then return end;worldInstalled=true
 wrap(WorldPVPArrayLogic,'initAtkArray',function()initWorld(TeamArrayType.WorldPVP_ATK)end)
 wrap(WorldPVPArrayLogic,'initDefArray',function()initWorld(TeamArrayType.WorldPVP_DEF)end)
 wrap(WorldPVPArrayLogic,'getTotalBp',function()
  local s=Offline.state;local kind=WorldPVPArrayLogic.arrayType
  local teams=worldTeams(kind);local members={}
  for _,team in ipairs(teams)do
   for _,member in ipairs(team.members)do members[#members+1]=member end
  end
  local witness=B.inputs(s,members,0)
  witness.teams=teams
  local cached=bpCache[kind]
  if cached and require('offline/TrumpProfiles').equal(cached.input,witness)then return cached.value end
  local value=require('offline/TrumpEffectCatalog').withStatic(function()
   local total=0
   for _,team in ipairs(teams)do
    if #team.members>0 then total=total+B.calculate(s,team.members,team.leader)end
   end
   return total
  end)
  bpCache[kind]={input=clone(witness),value=value};return value
 end)
 wrap(WorldPVPArrayLogic,'saveAtkArray',function()
  return guard(function()
   local ts=worldTeams(TeamArrayType.WorldPVP_ATK);W.validate(Offline,ts)
   persist(function(s)
    s.localWorldArena.teams=clone(ts);s.localWorldArena.attackSaved=true;s.localWorldArena.attackPresetVersion=1
    for _,t in ipairs(s.localWorldArena.teams)do t.recommendedBP=nil end
   end,true)
   WorldPVPArrayUI.hideUI();WorldPVPMatchUI.showPVPMatchPage()
   messagebox:create1('提示','进攻阵容已保存，重启后保留。')
  end)
 end)
 wrap(WorldPVPArrayLogic,'saveDefArray',function()
  return guard(function()
   local ts=worldTeams(TeamArrayType.WorldPVP_DEF);W.validate(Offline,ts)
   persist(function(s)s.localWorldArena.defTeams=clone(ts)end,true);syncWorld();WorldPVPArrayLogic:onSaveDefArray()
  end)
 end)
 wrap(WorldPVPLogic,'getLeftAtkTimes',function()return W.remaining(Offline)end)
 wrap(WorldPVPLogic,'reqMatch',function(_,change)
  return guard(function()return startMatch(true,change)end)
 end)
 wrap(WorldPVPLogic,'reqFight',function()return defer(worldFight)end)
 wrap(WorldPVPLogic,'reqTopRank',function()
  return defer(function()
   local list={};for i=1,30 do local p=opponent(true,i);list[#list+1]={gid=p.gid,score=p.clusterPvp.score,bp=p.bp*5}end
   list[#list+1]={gid=copyGid(CardRole.roleData.gid),score=WorldPVPLogic:getSelfPVPScore(),bp=WorldPVPArrayLogic:getTotalBp()}
   table.sort(list,function(a,b)return a.score>b.score end)
   local bp=clone(list);table.sort(bp,function(a,b)return a.bp>b.bp end)
   WorldPVPLogic.S2CClusterPvpTop={list=list,lastList={},bpList=bp};WorldPVPRankUI.initData()
  end)
 end)
 wrap(WorldPVPLogic,'reqLeadInfo',function()
  return defer(function()WorldPVPLogic.leaderInfos={list={}};WorldPVPLogic:rspGetLeaderInfo()end)
 end)
 wrap(WorldPVPLogic,'reqPromoteAward',function()WorldPVPLogic.promoteAward=nil;return true end)
 wrap(WorldPVPLogic,'getLeadAward',function()messagebox:create1('提示','本地人机比赛没有跨服赛季奖励。');return false end)
 wrap(WorldPVPFightUI,'fightStart',function()
  WorldPVPFightUI.iCurrRound=#WorldPVPFightUI.ClusterPvpRecord.winList+1
  WorldPVPFightUI.fightEnd();WorldPVPFightUI.updateList()
 end)
end
local function install()
 if installed then return end;installed=true
 wrap(PlayerInfo,'checkAndReqPlayerInfo',function(self,gids,reason)
  local rest={};for _,g in ipairs(gids)do if not bot(g)and not CardRole:IsSelf(g)then rest[#rest+1]=g end end
  if #rest>0 then return self:queryPlayerInfos(rest,reason)end
 end)
 wrap(PlayerInfo,'queryOnePlayerInfo',function(self,g,reason)
  if bot(g)then return end
  -- Preserve non-arena player lookup.
  local msg=card_cs_pb.CltPkgBody();msg.msg2s.type=card_cs_pb.MISC
  msg.msg2s.cardMisc.cmd=card_cs_pb.QUERY_OTHER_PLAYER
  local q=msg.msg2s.cardMisc.queryOtherPlayer;q.Content.reason=reason or 0;q.Content.all=1
  local x=q.OtherGIDs:add();x.high=g.high;x.low=g.low;return NetEngine:SendMsgToSvr(msg)
 end)
 wrap(PVPSystem,'GetLeftAtkTimes',function()return 999 end)
 wrap(PVPSystem,'ReqMatchFromSrv',function(_,change)
  return guard(function()return startMatch(false,change)end)
 end)
 wrap(PVPSystem,'ReqGroupInfo',function()syncPVP();return true end)
 wrap(PVPSystem,'ReqPromoteAward',function()PVPSystem.promoteAward=nil;return true end)
 wrap(PVPRankSystem,'ReqGroupRankGidList',function()return true end)
 wrap(PVPRankSystem,'ReqTopRankGidList',function()return true end)
 wrap(PVPLogSystem,'ReqLogItemDetail',function()return true end)
 wrap(TeamManager,'SendNewTeam',function(_,t)
  if t.teamType==TeamArrayType.PVP_DEF then
   local team=teamFromObject(t);persist(function(s)s.localArena.defTeam=clone(team)end,false)
   apply(TeamArrayType.PVP_DEF,team);EventMgr:postEvent(EVENTTYPE_TEAM,EVENTTYPE_TEAM_UPDATE_TEAMLIST)
  end
 end)
 wrap(FightArrayMgr,'sendPVPDefArray',function(_,a)
  persist(function(s)s.localArena.defTeam=teamFromArray(a)end,false);return true
 end)
 local oldLoad=FightArrayData.loadFromClient
 FightArrayData.loadFromClient=function(a)
  if offline()and a.arrayType==TeamArrayType.PVP_ATK then
   local t=Offline.state.localArena.attackTeam or {members=Offline.state.team,leader=Offline.state.leader}
   a:clear();a.leaderInstID=t.leader;for _,m in ipairs(t.members)do a.data[m.arrayPos]=m.instID end;return
  end;return oldLoad(a)
 end
 local oldSave=FightArrayData.save
 FightArrayData.save=function(a)
  if offline()then
   if a.arrayType==TeamArrayType.PVP_ATK then persist(function(s)s.localArena.attackTeam=teamFromArray(a)end,false);return end
   if a.arrayType>TeamArrayType.WorldPVP_DEF and a.arrayType<=TeamArrayType.WorldPVP_DEF+5
    or a.arrayType>TeamArrayType.WorldPVP_ATK and a.arrayType<=TeamArrayType.WorldPVP_ATK+5 then return end
  end;return oldSave(a)
 end
 local oldWatch=FightVedio.watchPVPVedioByServer
 FightVedio.watchPVPVedioByServer=function(r,reason)
  if offline()and bot(r.gid)then
   local last=Offline.state.localArena.last
   if last and last.ticket==r.localTicket then play(clone(last))
   else messagebox:create1('提示','仅保留最近一场的完整回放，旧战绩仍保留。')end;return true
  end;return oldWatch(r,reason)
 end
 local oldCluster=FightVedio.watchClusterVedio
 FightVedio.watchClusterVedio=function(idx,reason)
  if offline()and idx.GID.high==900097 then
   local last=Offline.state.localWorldArena.last;local i=idx.Idx.low+1
   if not last or last.ticket~=idx.GID.low or not last.rounds[i]then
    messagebox:create1('提示','仅保留最近一场的完整回放。');return false
   end
   local r=clone(last.rounds[i]);r.returnMode='world';r.ratingBefore=last.ratingBefore;r.rating=last.rating
   r.targetRating=last.targetRating;r.battle.ladder.pvpScore=0
   r.battle.guildFight={firstOne=1,arraySeqA=i,arraySeqB=i}
   WorldPVPFightUI.iWatchNum=i
   WorldPVPFightUI.ClusterPvpRecord=logs(true,{last})[1]
   WorldPVPFightUI.roleGidA=CardRole.roleData.gid;WorldPVPFightUI.roleGidB=WorldPVPFightUI.ClusterPvpRecord.gid
   play(r);return true
  end;return oldCluster(idx,reason)
 end
end
local function prepareEntry(world,selTab)
 local key=world and 'world-entry' or 'arena-entry'
 local title=world and '唯吾独尊' or '竞技场'
 local scene=g_runscenename
 local function show()
  if world then WorldPVPLayer.show(selTab)else PVPLayer.ShowPVPPage(selTab)end
 end
 if Work.busy() or Offline.scheduled or #Offline.pending>0 then
  return Queue.wait(key,scene,show)
 end
 local a=Offline.state.localWorldArena
 if (world and a and a.attackPresetVersion==1) or (not world and Offline.state.localArena)then return false end
 local started=Work.start(Offline,{},function()
  if world then W.init(Offline)else A.init(Offline)end
 end,function(ok,why,cancelled)
  if indicator then indicator:DestroyWaitingUI()end
  if g_runscenename~=scene or cancelled then return end
  if ok then show()else messagebox:create1(title,tostring(why):match('^[^\n]+'))end
 end)
 if started and indicator then indicator:CreateWaitingUI()end
 return started
end
function N.prepareWorldEntry(selTab)return prepareEntry(true,selTab)end
function N.prepareArenaEntry(selTab)return prepareEntry(false,selTab)end
function N.prepare(world)
 install()
 if not world then A.init(Offline)end
 -- A cached v99 match may contain weak bots or developer cards. Retire only
 -- those unplayed tickets; completed receipts and saved squads stay intact.
 local a=Offline.state.localArena;local w=Offline.state.localWorldArena
 if a and a.pending and a.pending.botVersion~=A.botVersion or w and w.pending and w.pending.botVersion~=A.botVersion then
  persist(function(s)
   if s.localArena and s.localArena.pending and s.localArena.pending.botVersion~=A.botVersion then s.localArena.pending=nil end
   if s.localWorldArena and s.localWorldArena.pending and s.localWorldArena.pending.botVersion~=A.botVersion then s.localWorldArena.pending=nil end
  end)
 end
 if world then
  installWorld();W.init(Offline);syncWorld();initWorld(TeamArrayType.WorldPVP_DEF);return
 end
 syncPVP()
 if not loaded[TeamArrayType.PVP_DEF]then
  apply(TeamArrayType.PVP_DEF,Offline.state.localArena.defTeam or{members=Offline.state.team,leader=Offline.state.leader})
  loaded[TeamArrayType.PVP_DEF]=true
 end
end
return N
