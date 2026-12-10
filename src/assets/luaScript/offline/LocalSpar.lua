-- Free local exhibition battles. No account reward, ticket, rating or disk write.
local S={};local A=require('offline/LocalArena');local Work=require('offline/TrustWork')
local preview,generation,busy=nil,0,false
local function copy(v)
 if type(v)~='table'then return v end
 local out={};for k,x in pairs(v)do Work.check('spar-copy');out[k]=copy(x)end;return out
end
local function key(g)return g and tostring(g.high)..':'..tostring(g.low)end
function S.canOpen(g)
 if not Offline or Offline.online or not g or not Offline.state then return false end
 local own=Offline.state.role.gid
 return key(g)~=key(own)and type(g.high)=='number'and type(g.low)=='number'and(g.high>=900000 or g.low==910000001)
end
function S.ready(g)
 return preview and preview.key==key(g)and PlayerInfo and PlayerInfo.playerInfos[g.high..'-'..g.low]==preview.player
end
local function packet(O,p)
 return O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.QUERY_OTHER_PLAYER,queryOtherPlayer={players={p},Content={reason=4,all=1}}}).msg2c.cardMisc.queryOtherPlayer.players[1]
end
function S.prepare(O,g,name)
 assert(S.canOpen(g),'仅可与本地对手切磋')
 local seed=(g.low*7919+g.high*97)%2147483646+1;local index=g.low%30+1
 local enemy=A.opponent(O,index,seed,nil,nil,true);local team={}
 for _,u in ipairs(enemy.enemies)do
  local c=u.base;team[#team+1]={resID=c.resID,level=c.level,hp=c.hp,atk=c.atk,ultiSkillLv=c.ultiSkillLv,leaderSkillID=c.leaderSkillID}
 end
 local p=packet(O,{gid={high=g.high,low=g.low},name=name or enemy.name,team=team,level=120,openid='',world=1,type=card_cs_pb.STRANGER,
  bp=enemy.teamPower,vipLevel=0,missionFinish=0,guild={gid={high=0,low=0},name='',post=0}})
 return {key=key(g),gid={high=g.high,low=g.low},seed=seed,enemy=enemy,player=p}
end
function S.battle(O,p)
 assert(p and S.canOpen(p.gid),'切磋对手无效')
 local shadow={state=copy(O.state)};function shadow.find(id)for _,c in ipairs(shadow.state.cards)do if c.instID==id then return c end end end
 local battle,won=A.battle(shadow,p.enemy,p.seed,{members=shadow.state.team,leader=shadow.state.leader})
 return {returnMode='spar',profileGid=p.gid,name=p.player.name,battle=battle,won=won,reward=0,ratingBefore=0,rating=0}
end
local function wait(show)if indicator then if show then indicator:CreateWaitingUI()else indicator:DestroyWaitingUI()end end end
local function run(fn,done)
 if busy or Work.busy()or require('offline/LocalArenaUI').busy()then return false end
 busy=true;local result
 local started=Work.start(Offline,{},function()result=fn()end,function(ok,why)
  busy=false;wait(false);if ok then done(result)else messagebox:create1('本地切磋',tostring(why))end
 end)
 if started then wait(true)else busy=false;messagebox:create1('本地切磋','请等当前操作完成后重试。')end
 return started
end
function S.open(g,reason,tab)
 if not S.canOpen(g)or busy or Work.busy()or require('offline/LocalArenaUI').busy()then return false end
 local gid={high=g.high,low=g.low};local old=PlayerInfo:getPlayerByGID(g);local name=old and old.name
 generation=generation+1;local token=generation;local scene=g_runscenename
 return run(function()return S.prepare(Offline,gid,name)end,function(p)
  if generation~=token or g_runscenename~=scene then return end
  local own=Offline.state.role;local ownKey=own.gid.high..'-'..own.gid.low
  if not PlayerInfo.playerInfos[ownKey]then PlayerInfo.playerInfos[ownKey]=packet(Offline,{gid={high=own.gid.high,low=own.gid.low},name=own.name,level=own.level,bp=own.bp or 0,type=card_cs_pb.SELF,guild={gid={high=0,low=0},name='',post=0}})end
  preview=p;PlayerInfo.playerInfos[gid.high..'-'..gid.low]=p.player;PlayerInfo.playerCacheTimes[gid.high..'-'..gid.low]=GetServerTime()
  PlayerInfoUI:show(gid,reason,tab)
 end)
end
function S.confirm(g,reason)
 if not S.ready(g)then return S.open(g,reason)end
 local p=preview;local layer=PlayerInfoUI.layer
 messagebox:create4('免费切磋','使用双方主页阵容进行本地切磋，免费且无奖励。是否开始？',function()
  if PlayerInfoUI.layer~=layer or key(PlayerInfoUI.playerGID)~=p.key then return end
  run(function()local r=S.battle(Offline,p);r.profileReason=reason;return r end,function(r)
   if PlayerInfoUI.layer~=layer then return end
   local entry=g_runscenename;PlayerInfoUI:hide();require('offline/LocalArenaUI').play(r,function()return g_runscenename==entry end)
  end)
 end)
end
function S.back(r)
 if r and r.profileReason==PlayerInfoReason.TreasureSecret then AwardTreasureSecretUI:show()
 else PVPLayer.ShowPVPPageByTab(PVPTabType.Main)end
 if r and S.canOpen(r.profileGid)then PlayerInfoUI:show(r.profileGid,r.profileReason)end
end
return S
