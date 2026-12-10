local U={};local A=require('offline/LocalArena');local playback;local cleanupEntry
-- Keep only the latest battle's skill references, not every historical replay.
local cachedSkills={}
local function stopCleanup()
 if cleanupEntry then CCDirector:sharedDirector():getScheduler():unscheduleScriptEntry(cleanupEntry);cleanupEntry=nil end
end
local function label(parent,text,x,y,size)
 local n=CCLabelTTF:create(text,'Arial',size or 22);n:setPosition(ccp(x,y));parent:addChild(n);return n
end
local function button(parent,text,x,y,fn,width)
 local n=CCControlButton:create(CCLabelTTF:create(text,'Arial',22),CCScale9Sprite:create('image/config/system/btn_guest_login.png'))
 n:setPreferredSize(CCSizeMake(width or 175,48));n:setPosition(ccp(x,y));n:setTouchPriority(g_Priority_ThirdLayer_Button_Default or -140)
 n:addHandleOfControlEvent(fn,CCControlEventTouchUpInside);parent:addChild(n);return n
end
local function release(p)
 if p.released then return end;p.released=true
 local scheduler=CCDirector:sharedDirector():getScheduler()
 if p.entry then scheduler:unscheduleScriptEntry(p.entry);p.entry=nil end
 if p.streaming then
  for id in pairs(cachedSkills)do if not p.usedSkills[id]then LoadingSys:RemoveSkillRes(id);cachedSkills[id]=nil end end
 end
 if not p.trimmed then
  for _,id in ipairs(p.added)do LoadingSys:RemoveSkillRes(id);cachedSkills[id]=nil end
 end
 stopCleanup();local cursor=1
 cleanupEntry=scheduler:scheduleScriptFunc(function()
  local ok,err=xpcall(function()
  local started=os.clock()
  while cursor<=#LoadingSys.tblLoadRes do
   local v=LoadingSys.tblLoadRes[cursor];local advance=true
   if v.nRef<=0 then
    local pool=v.bCCBI and LoadingSys.mapCCBIInfoTbl[v.fullPath]
    if pool and pool.nCount>0 then
     local i=pool.nCount
     if not pool.tblCCBIUse[i]then
      local node=pool.tblCCBI[i]
      if node then node.Node:cleanup();node.Node:release();node.Reader:release()end
      pool.tblCCBI[i]=nil;pool.tblCCBIUse[i]=nil;pool.nCount=i-1
      if pool.nCount==0 then LoadingSys.mapCCBIInfoTbl[v.fullPath]=nil;v.bLoad=false else advance=false end
     end
    else LoadingSys:RemoveOneRes(v)end
   end
   if advance then cursor=cursor+1 end
   if os.clock()-started>=0.004 then return end
  end
  scheduler:unscheduleScriptEntry(cleanupEntry);cleanupEntry=nil
  end,debug.traceback)
  if not ok then stopCleanup();if CCLuaLog then CCLuaLog('Arena cleanup: '..tostring(err))end end
 end,0,false)
end
function U.finish()
 local stream=require('offline/ArenaStream').current()
 if stream then require('offline/ArenaStream').clear(stream);if not stream.committed then require('offline/TrustWork').cancel()end end
 local p=playback;playback=nil;if p then release(p)end
end
function U.currentRecord()return playback and playback.record end
function U.updateRecord(record)if playback then playback.record=record end end
function U.prepareOpening()
 local p=playback;if not p then return false end
 if not p.openingRound then return true end
 if not U.prepareRound(p.openingRound)then return false end
 p.openingRound=nil;return true
end
function U.prepareRound(round)
 local p=playback;if not p then return false end
 if LoadingSys.bLoading then return false end
 local start=os.clock()
 local prep=p.roundPreparation
 if not prep or prep.round~=round then prep={round=round,action=1,resource=1,scan=not p.resourcesReady};p.roundPreparation=prep end
 while prep.action<=#round.actions do
  local id=round.actions[prep.action].ID
  if card_active_skill_desc[id]then p.usedSkills[id]=true end
  if card_active_skill_desc[id]and not cachedSkills[id]then
   LoadingSys:LoadSkillRes(id);cachedSkills[id]=true;prep.scan=true;p.resourcesReady=false
  end
  prep.action=prep.action+1
  if os.clock()-start>=0.004 then return false end
 end
 if not prep.scan then return true end
 while prep.resource<=#LoadingSys.tblLoadRes do
  local v=LoadingSys.tblLoadRes[prep.resource];local immediate=LoadingSys.bFinishImmed
  LoadingSys.bFinishImmed=false
  local ok,err=pcall(LoadingSys.LoadOneRes,LoadingSys,v);LoadingSys.bFinishImmed=immediate
  if not ok then error(err)end
  if v.nRef<=0 or v.bLoad then prep.resource=prep.resource+1 end
  if os.clock()-start>=0.004 then return false end
 end
 p.resourcesReady=true
 return true
end
function U.busy()return playback~=nil end
function U.cancelPreparation()if playback and not playback.started then U.finish()end end
function U.result()
 local r=playback and playback.record
 if not r then FightVedio.watchOver();return end
 if r.returnMode=='spar'then messagebox:create1(r.won and '切磋胜利'or '切磋失利','免费切磋，无资源消耗和奖励。',nil,nil,function()FightVedio.watchOver()end);return end
 if r.returnMode=='journey'then require('offline/JourneyUI').result(r);return end
 if r.returnMode=='realmRaid'then require('offline/RealmRaidUI').result(r);return end
 if r.returnMode=='war'then require('offline/LocalWarUI').result(r);return end
 if r.returnMode=='world'then require('offline/LocalWorldArenaUI').roundResult(r);return end
 messagebox:create1(r.won and '竞技场胜利' or '竞技场失利',
  r.name..'\n积分：'..r.ratingBefore..' → '..r.rating..'\n金币：+'..r.reward..'\n回放不会重复发奖',
  nil,nil,function()FightVedio.watchOver()end)
end
function U.play(record,live,status)
 if playback then messagebox:create1('提示','战斗正在播放或准备，请稍后再试');return end
 -- Serialize resource mutation: suspend idle cleanup before borrowing pools again.
 stopCleanup()
 FightSysInclude()
 local p={started=false,record=record,elapsed=0,added={},streaming=record.stream};playback=p
 local ids,seen={},{}
 if record.stream then
  for _,side in ipairs({record.battle.array.selfArray,record.battle.array.enemyArray})do for _,unit in ipairs(side)do
   local h=card_hero_desc[unit.resid]or{}
   for _,id in ipairs({h.NormalSkillID or 0,h.UltiSkillID or 0})do if id~=0 and card_active_skill_desc[id]and not seen[id]then ids[#ids+1]=id;seen[id]=true end end
  end end
 end
 for _,r in ipairs(record.battle.rounds)do for _,act in ipairs(r.actions)do
  if card_active_skill_desc[act.ID]and not seen[act.ID]then ids[#ids+1]=act.ID;seen[act.ID]=true end
 end end
 p.usedSkills=seen
 if record.stream then p.openingRound={actions={}};for _,id in ipairs(ids)do p.openingRound.actions[#p.openingRound.actions+1]={ID=id}end end
 local cursor,resource=1,1;local scheduler=CCDirector:sharedDirector():getScheduler()
 p.entry=scheduler:scheduleScriptFunc(function(dt)
  local ok,err=xpcall(function()
   if not live()then U.finish();return end
   if record.stream then
    scheduler:unscheduleScriptEntry(p.entry);p.entry=nil;p.started=true;p.trimmed=true
    -- The scene enters with initial cards only. First-use skill resources are
    -- time-sliced at the native playback boundary rather than before entry.
    FightVedio.l_vedioReason=9002;FightVedio.l_CSPvpRecord={name=record.name,targetRank=record.ratingBefore*100}
    record.stream.entered=true
    local before=Fightsystem.fightScene
    Fightsystem.enterWatchVedio(card_cs_pb.WATCH_PVP,record.battle,9002)
    if not Fightsystem.fightScene or Fightsystem.fightScene==before then error('战斗画面未能打开')end
    return
   end
   p.elapsed=p.elapsed+(dt or 1/60)
   if p.elapsed>30 then error('资源准备超时，请重试录像（不会重复结算）')end
   if LoadingSys.bLoading then return end
   local start=os.clock()
   while cursor<=#ids do local id=ids[cursor]
    if not cachedSkills[id]then LoadingSys:LoadSkillRes(id);cachedSkills[id]=true;p.added[#p.added+1]=id end
    cursor=cursor+1
    if os.clock()-start>=0.004 then return end
   end
   if not p.trimmed then
    for id in pairs(cachedSkills)do if not seen[id]then LoadingSys:RemoveSkillRes(id);cachedSkills[id]=nil end end
    p.trimmed=true
   end
   while resource<=#LoadingSys.tblLoadRes do
    local v=LoadingSys.tblLoadRes[resource];local immediate=LoadingSys.bFinishImmed;LoadingSys.bFinishImmed=false
    local good,why=pcall(LoadingSys.LoadOneRes,LoadingSys,v);LoadingSys.bFinishImmed=immediate
    if not good then error(why)end
    if v.nRef<=0 or v.bLoad then resource=resource+1 end
    if os.clock()-start>=0.004 then return end
   end
   scheduler:unscheduleScriptEntry(p.entry);p.entry=nil;p.started=true
   local reasons={spar=9005,world=9003,war=9004,journey=9006,realmRaid=9007}
   local reason=reasons[record.returnMode] or 9002
   FightVedio.l_vedioReason=reason;FightVedio.l_CSPvpRecord={name=record.name,targetRank=(record.targetRating or record.ratingBefore or 0)*100}
   local before=Fightsystem.fightScene
   Fightsystem.enterWatchVedio(card_cs_pb.WATCH_PVP,record.battle,reason)
   if reason==9007 and (not Fightsystem.fightScene or Fightsystem.fightScene==before)then
    error('战斗画面未能打开，可重试战报')
   end
  end,debug.traceback)
  if not ok then U.finish();if live()then if status then status:setString('播放失败，可重试最近一场')end;messagebox:create1('战斗播放',tostring(err):match('^[^\n]+'))end end
 end,0,false)
end
function U.hide()
 local scene=GetMainScene();local layer=scene:getChildByTag(g_tagPVPLayer)
 if layer then layer:removeFromParentAndCleanup(true)end
end
function U.show(mode)
 local scene=GetMainScene();U.hide()
 local layer=CCLayer:create();layer:setPosition(ccp(g_WinSize.width/2-310,110))
 local body=CCNode:create();layer:addChild(body)
 local live,busy=true,false;local tab=mode or 'main';local page=1
 local status=label(layer,'本地人机竞技场',310,615,25);local draw
 local function invoke(fn)
  if busy or not live or playback then return end;busy=true
  local ok,err=xpcall(fn,debug.traceback);busy=false
  if not ok then messagebox:create1('本地竞技场',tostring(err):match('^[^\n]+'))end
  if live then draw()end
 end
 draw=function()
  body:removeAllChildrenWithCleanup(true)
  local a=A.profile(Offline)
  status:setString('本地竞技场 · '..A.tier(a.rating)..' · '..a.rating..'分')
  button(body,'挑战',115,545,function()tab='main';draw()end)
  button(body,'排行榜',310,545,function()tab='rank';page=1;draw()end)
  button(body,'战绩',505,545,function()tab='log';page=1;draw()end)
  if tab=='rank'then
   local list=A.rank(Offline);local first=(page-1)*7+1
   for i=first,math.min(#list,first+6)do local r=list[i]
    label(body,i..'. '..r.name..(r.bot and ''or ' [我]')..'  '..r.rating..'分',310,475-(i-first)*48,21)
   end
   button(body,'上一页',170,105,function()page=math.max(1,page-1);draw()end)
   button(body,'下一页',450,105,function()page=math.min(math.ceil(#list/7),page+1);draw()end)
  elseif tab=='log'then
   local first=(page-1)*6+1
   for i=first,math.min(#a.reports,first+5)do local r=a.reports[i]
    label(body,(r.won and '胜' or '负')..' '..r.name..'  '..r.ratingBefore..'→'..r.rating..'  金币+'..r.reward,310,475-(i-first)*52,20)
   end
   if #a.reports==0 then label(body,'还没有完成的比赛',310,410)end
   button(body,'上一页',170,125,function()page=math.max(1,page-1);draw()end)
   button(body,'下一页',450,125,function()page=math.min(math.max(1,math.ceil(#a.reports/6)),page+1);draw()end)
   if a.last then button(body,'回放最近一场（不重复发奖）',310,60,function()U.play(a.last,function()return live end,status)end,400)end
  else
   label(body,'使用主页当前阵容，不需要助战或联网',310,475,21)
   label(body,'胜利金币+10000，失败+2000；不消耗体力',310,430,20)
   label(body,'累计胜利 '..a.wins..'  失败 '..a.losses,310,385,21)
   if a.pending then
    label(body,a.pending.name..' · '..a.pending.rating..'分',310,330,23)
    local names={};for _,u in ipairs(a.pending.enemies)do names[#names+1]=card_hero_desc[u.resid].Name end
    label(body,table.concat(names,' / '),310,285,17)
    button(body,'挑战当前对手',310,225,function()invoke(function()
     local r=A.challenge(Offline,a.pending.ticket);status:setString('正在准备战斗动画…')
     U.play(r,function()return live end,status)
    end)end,330)
   else label(body,'先匹配人机，再确认挑战',310,305)end
   button(body,a.pending and '更换人机对手' or '匹配人机对手',310,155,function()invoke(function()A.match(Offline)end)end,330)
   if a.last then button(body,'播放最近一场',310,85,function()U.play(a.last,function()return live end,status)end,330)end
  end
 end
 layer:registerScriptHandler(function(event)
  if event=='cleanup'then live=false;if playback and not playback.started then U.finish()end end
 end)
 scene:addChild(layer,g_order_other,g_tagPVPLayer)
 showBackground();RoleinfoLayer.showRoleinfo();NavbarLayer.showNavbar();g_runscenename=g_tagPVPLayer
 draw();return layer
end
return U
