-- Original CocosBuilder documents and controls; local data replaces server state.
local U={};local W=require('offline/LocalWar');local R=W.rules
local Work=require('offline/TrustWork');local P=require('offline/LocalArenaUI')
local cell,series,prepareRosterPower
local config={
 guild={file='gangfight_main',doc='GangfightMainLayer',tabs={{'field','btnCity','layerCity'},{'rank','btnRank','layerRank'},{'log','btnRecord','layerRecord'},{'log','btnReport','layerReport'}}},
 worldguild={file='worldgangfight_main',doc='WorldGangfightMainLayer',tabs={{'field','btnCity','layerCity'},{'rank','btnRank','layerRank'},{'log','btnRecord','layerRecord'},{'log','btnReport','layerReport'},{'rank','btnGuild','layerGuild'}}},
 camp={file='campfight_main',doc='CampfightMainLayer',tabs={{'field','btnBase','layerBase'},{'rank','btnBp','layerBp'},{'rank','btnRank','layerRank'},{'log','btnReport','layerReport'}}},
 world={file='worldfight_main',doc='WorldFightMainLayer',tabs={{'field','btnMain','layerMain'},{'rank','btnRank','layerRank'},{'log','btnRecord','layerRecord'},{'log','btnReport','layerReport'}}},
 challenge={file='challenge_ui',doc='ChallengeUILayer',tabs={{'field','btnArena','layerArena'},{'rank','btnRank','layerRank'},{'log','btnRecord','layerRecord'}}}}
config.putian=config.challenge
local function tournament(key)return R.isTournament(key)end
local function teamPower(state,team,key)
 if key=='putian'then return require('offline/PutianCompetition').teamPower(state,team)end
 return require('offline/BattlePower').calculate(state,team.members,team.leader)
end
U.config=config
local function text(parent,value,x,y,size,width)
 local n=CCLabelTTF:create(value,'Helvetica',size or 22)
 if width then n:setDimensions(CCSizeMake(width,0));n:setHorizontalAlignment(kCCTextAlignmentCenter)end
 n:setPosition(ccp(x,y));parent:addChild(n);return n
end
local function visible(n,v)if n then n:setVisible(v)end end
local function set(t,k,v)if t[k]then t[k]:setString(tostring(v))end end
local function arrow(parent,frame,x,y,fn,enabled)
 local control=CCControlButton:create(CCLabelTTF:create('','Helvetica',1),CCScale9Sprite:createWithSpriteFrameName(frame))
 control:setPreferredSize(CCSizeMake(38,42));control:setPosition(ccp(x,y));control:setTouchPriority(-150)
 control:setEnabled(enabled);control:addHandleOfControlEvent(fn,CCControlEventTouchUpInside);parent:addChild(control)
 return control
end
local function on(t,key,fn,priority)
 local n=t[key];if not n then return end
 n:setTouchPriority(priority or -130);n:addHandleOfControlEvent(fn,CCControlEventTouchUpInside)
end
local function err(value)messagebox:create1('单机活动',tostring(value):match('^[^\n]+'))end
local function native(file,doc,callbacks)
 local t=callbacks or{};local previous=ccb[doc];ccb[doc]=t
 local ok,node=pcall(CCBReaderLoad,file..'.ccbi',CCBProxy:create(),false,'')
 if not ok or not node then ccb[doc]=previous;error(node or('界面未加载：'..file))end
 node=tolua.cast(node,'CCLayer')
 if not node then ccb[doc]=previous;error('界面类型无效：'..file)end
 return node,t,function()if ccb[doc]==t then ccb[doc]=previous end end
end
local function cancelBuild(s)
 if s.buildTimer then
  SchedulerCom:unscheduleScriptEntry(s.buildTimer)
  s.buildTimer=nil
 end
end
local function buildOverFrames(s,steps)
 cancelBuild(s)
 local current=1
 local entry
 entry=SchedulerCom:scheduleScriptFunc(function()
  if s.buildTimer~=entry then return end
  if not s.live or U.session~=s then cancelBuild(s);return end
  local ok,why=pcall(steps[current])
  current=current+1
  if not ok or current>#steps then cancelBuild(s)end
  if not ok then err(why)end
 end,0,false)
 s.buildTimer=entry
end
local function closeModal(s)
 if s.modal then local n=s.modal;s.modal=nil;n:removeFromParentAndCleanup(true)end
 if s.modalRestore then s.modalRestore();s.modalRestore=nil end
end
function U.hide()
 local s=U.session;if not s then return end
 cancelBuild(s)
 require('offline/GuildFieldPresentation').close(s)
 U.session=nil;U.layer=nil;s.live=false;if U.selector and U.selector.session==s then U.selector=nil end
 if s.busy and Work.busy()then Work.cancel()end
 closeModal(s)
 if s.fieldRoot then s.fieldRoot:removeFromParentAndCleanup(true);s.fieldRoot=nil;s.battleUI=nil end
 if s.fieldRestore then for i=#s.fieldRestore,1,-1 do s.fieldRestore[i]()end;s.fieldRestore=nil end
 if s.mapHud then s.mapHud:removeFromParentAndCleanup(true);s.mapHud=nil end
 if s.mapHudRestore then s.mapHudRestore();s.mapHudRestore=nil end
 if s.layer then s.layer:removeFromParentAndCleanup(true);s.layer=nil end
 for i=#s.restore,1,-1 do s.restore[i]()end
end
local function invoke(s,fn,after)
 if not s.live or s.busy or Work.busy()or P.busy()then return false end
 s.busy=true;if s.battleUI then set(s.battleUI,'msg','正在结算本轮对战，请稍候');set(s.battleUI,'entryTips','正在结算对战，请稍候')end;local result
 local started=Work.start(Offline,{},function()result=fn();if tournament(s.key) and s.custom=='team' and prepareRosterPower then prepareRosterPower(s)end end,function(ok,why)
  s.busy=false;if not s.live or U.session~=s then return end
  s.finishing=true
  if not ok then err(why)elseif after then after(result)end
  s.finishing=false
  if s.live and U.session==s then
   s.draw()
   if s.pendingSeries then local record=s.pendingSeries;s.pendingSeries=nil;series(s,record)end
  end
 end)
 if not started then s.busy=false;err('请等当前操作完成后再试')end
 return started
end
local function replay(s,record)
 if record then
  if record.matches then
   if s.finishing then s.pendingSeries=record;return end
   return series(s,record)
  end
  P.play(record,function()return s.live and U.session==s end)
 end
end
local function enroll(s,camp,newRound,after)
 return invoke(s,function()
  if s.key=='world' and not newRound then return W.signupWorld(Offline,camp) end
  return W.enroll(Offline,s.key,camp,newRound)
 end,after)
end
local function attack(s,id,returnPage)
 if not id then return end
 closeModal(s)
 return invoke(s,function()
  local v=W.profile(Offline,s.key)
  if not v.enrolled then W.enroll(Offline,s.key,1)end
  return W.play(Offline,s.key,id)
 end,function(r)
  if returnPage=='guildfield'then s.fieldRecord=r
  else r.returnPage=returnPage;replay(s,r)end
 end)
end
local function showRules(s)messagebox:create1(R.mode(s.key).name,R.help(s.key))end
local function chooseSide(s)
 if s.busy then return end
 closeModal(s)
 local callbacks={OnBtnClosed=function()if not s.busy then closeModal(s)end end}
 callbacks.OnBtnSmallClosed=callbacks.OnBtnClosed;callbacks.OnBtnApplyClicked=function()end
 local node,t,restore=native('gangfight_city_info','GangFightCityStatusLayer',callbacks)
 s.modal=node;s.modalRestore=restore
 node:registerScriptTouchHandler(function()return true end,false,-190,true);node:setTouchEnabled(true)
 set(t,'cityName','选择阵营');set(t,'starNum','');set(t,'victoryTeam','');set(t,'battleStatus','')
 visible(t.star,false);visible(t.topTitle,false);visible(t.teamNode,true);visible(t.fightNode,true);visible(t.applyNode,false);visible(t.awardNode,false)
 for _,name in ipairs({'vsbg','teamleaderIcon','fightTitle','team1','team2','hurt1','hurt2'})do visible(t[name],false)end
 on(t,'btnClose',callbacks.OnBtnClosed,-200)
 local parent=t.nodeRoot or node
 local names=s.key=='camp'and{'青龙','白虎'}or{'仙族','魔族','人族'}
 s.sideChoices={}
 for i,name in ipairs(names)do local camp=i
  local row,o=cell(s,'gangfight_rank_cell',i);row:setPosition(ccp(-278,90-(i-1)*140));parent:addChild(row)
  set(o,'lblName',name);set(o,'lblRanking','');set(o,'lblGuild','');set(o,'lblInfo','');set(o,'lblValue','')
  visible(o.spVipIcon,false);visible(o.spValue,false);visible(o.spHeadIcon,false)
  local hit=CCControlButton:create(CCLabelTTF:create('','Helvetica',1),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
  hit:setOpacity(0);hit:setPreferredSize(CCSizeMake(550,138));hit:setPosition(ccp(280,72));hit:setTouchPriority(-200)
  hit:addHandleOfControlEvent(function()
   if s.busy then return end
   local v=W.profile(Offline,s.key);enroll(s,camp,v.enrolled,function()closeModal(s)end)
  end,CCControlEventTouchUpInside);row:addChild(hit);s.sideChoices[camp]=hit
 end
 text(parent,'随时开战 · 次数不限',0,265,24)
 s.layer:addChild(node,100)
end
local function openBoxes(s)
 if s.busy then return end
 closeModal(s)
 local node,t,restore=native('rune_openbox','RuneOpenBoxLayer',{})
 s.modal=node;s.modalRestore=restore
 node:registerScriptTouchHandler(function()return true end,false,-190,true);node:setTouchEnabled(true)
 local function refresh(receipt)
  local v=W.profile(Offline,'camp')
  if t.nodeCard then
   t.nodeCard:removeAllChildrenWithCleanup(true)
   text(t.nodeCard,'剩余符文宝箱：'..v.boxes,210,70,23)
   if receipt then for i,item in ipairs(receipt.awards)do
    local icon=CommonFunc:GetScoreImage({scoreid=item.id,withFrame=true,withBg=true,withOutDraw=false,count=item.num})
    if icon then icon:setPosition(ccp(((i-1)%5)*105,-math.floor((i-1)/5)*100));t.nodeCard:addChild(icon)end
   end end
  end
  t.btnOpenOne:setEnabled(v.boxes>0);t.btnOpenAll:setEnabled(v.boxes>0)
 end
 local function draw(count)
  local v=W.profile(Offline,'camp')
  invoke(s,function()return W.openBoxes(Offline,v.revision,count)end,function(receipt)
   if s.modal==node then refresh(receipt)end
  end)
 end
 on(t,'btnClose',function()if not s.busy then closeModal(s)end end,-200)
 on(t,'btnOpenOne',function()draw(1)end,-200);on(t,'btnOpenAll',function()draw(10)end,-200)
 s.layer:addChild(node,100);refresh()
end
local function city(s,id)
 if s.busy then return end
 s.selected=id;closeModal(s)
 local t={};local node,_,restore
 t.OnBtnClosed=function()closeModal(s)end;t.OnBtnSmallClosed=t.OnBtnClosed
 t.OnBtnApplyClicked=function()
  local v=W.profile(Offline,s.key)
  if v.enrolled then closeModal(s);s.draw()else enroll(s,1,false,function()closeModal(s)end)end
 end
 node,t,restore=native('gangfight_city_info','GangFightCityStatusLayer',t)
 s.modal=node;s.modalRestore=restore
 node:registerScriptTouchHandler(function()return true end,false,-190,true);node:setTouchEnabled(true)
 local v=W.profile(Offline,s.key);local d=W.preview(Offline,s.key,id)
 set(t,'cityName',d.name);set(t,'starNum',id);set(t,'team1',Offline.state.localGuild and Offline.state.localGuild.name or '单机西游帮')
 set(t,'team2',d.name..'守军');set(t,'hurt1',v.wins..'胜');set(t,'hurt2',v.losses..'负')
 set(t,'victoryTeam',d.owner==v.camp and v.enrolled and '己方占领，可再次挑战'or '守军据守')
 set(t,'battleStatus','随时开战');visible(t.fightNode,false);visible(t.applyNode,true)
 set(t,'applyNum','');set(t,'applyLeftDay','随时报名，次数不限');set(t,'leftApplyTime','')
 if t.btnApply then t.btnApply:setTouchPriority(-200)end
 if t.btnSmallClose then t.btnSmallClose:setTouchPriority(-200)end
 if t.awardNode then
  text(t.awardNode,'胜利：'..R.rewardText(d.win),0,-130,18,440)
  text(t.awardNode,'失利：'..R.rewardText(d.loss),0,-205,18,440)
 end
 s.layer:addChild(node,100)
end
prepareRosterPower=function(s)
 local profile=W.profile(Offline,s.key)
 if s.rosterPowerState~=Offline.state then s.rosterPowerState=Offline.state;s.rosterPower={}end
 for i=1,3 do local team=profile.challengeTeams[i]or{members={},leader=0}
  local key=tostring(team.leader);for _,m in ipairs(team.members)do key=key..':'..m.instID..'@'..m.arrayPos end
  if s.rosterPower[key]==nil then
   local ok,power=pcall(teamPower,Offline.state,team,s.key)
   s.rosterPower[key]=ok and power or 0
  end
  Work.check('formation-power',true)
 end
end
local function roster(s)
 if s.busy then return end
 if R.mode(s.key).guild and W.profile(Offline,s.key).guildLocked then return messagebox:create1('帮战阵容','请先退出战场，再调整阵容')end
 if tournament(s.key) then return invoke(s,function()prepareRosterPower(s)end,function()s.custom='team';s.page=1;s.pick=nil end)end
 s.custom='team';s.page=1;s.pick=nil;s.draw()
end
local function worldSignup(s)
 if W.profile(Offline,'world').worldTeamSaved then chooseSide(s)
 else
  messagebox:create4('群雄逐鹿','请先保存阵容。现在设置阵容？',function()roster(s)end)
 end
end

-- The original challenge formation list uses gangfight_array and three native
-- gangfight_array_item rows. Card changes continue through the local ledger.
local function drawChallengeRoster(s,parent,v)
 local root,ui,restore=native('gangfight_array','GangfightArrayLayer',{})
 root:setPosition(ccp(-g_WinSize.width/2,-g_WinSize.height*.43));parent:addChild(root)
 root:registerScriptHandler(function(event)if event=='cleanup'then restore()end end)
 visible(ui.btnClearArray,false)
 local container=assert(ui.nodeArray,'原版阵容界面缺少列表')
 for i=1,3 do
  local index=i;local team=v.challengeTeams[i]or{members={},leader=0}
  local row,o=cell(s,'gangfight_array_item',i);row:setPosition(ccp(-276,280-i*180));container:addChild(row)
  set(o,'lblTitle','进攻阵容'..i)
  if s.rosterPowerState~=Offline.state then s.rosterPowerState=Offline.state;s.rosterPower={} end
  local key=tostring(team.leader);for _,m in ipairs(team.members)do key=key..':'..m.instID..'@'..m.arrayPos end
  local power=s.rosterPower[key]
  if not power then local ok,result=pcall(teamPower,Offline.state,team,s.key);power=ok and result or 0;s.rosterPower[key]=power end
  set(o,'lblTeamBp',power)
  local display={};for _,m in ipairs(team.members)do if m.instID==team.leader then display[1]=m;break end end
  for _,m in ipairs(team.members)do if m.instID~=team.leader then display[#display+1]=m end end
  for slot=1,5 do
   local position=slot;local member=display[slot];local head=o['nodeHead'..slot]
   visible(o['spSelectMember'..slot],not member)
   if member and head then local c=Offline.find(member.instID);local h=c and card_hero_desc[c.resID]
    if h then local icon=CommonFunc:GetCardImage({iResID=c.resID,eCardSizeType=CardSizeType.Head,withShader=false,withLv=true,lv=c.level,StrenLevel=h.StrenLevel,withMark=true});if icon then head:addChild(icon)end end
   end
   local b=o['btnSelectMember'..slot]
   if b then b:setEnabled(slot==1 or (team.leader~=0 and team.leader~=nil));on(o,'btnSelectMember'..slot,function()U.openChallengeSelector(s,index,position)end)end
  end
  visible(o.btnChangeOrder,i<3)
  if i<3 then on(o,'btnChangeOrder',function()invoke(s,function()return W.swapChallengeTeams(Offline,index,s.key)end)end)end
  on(o,'btnChangeArray',function()U.openChallengeSelector(s,index,1)end)
 end
 if downToolBar and downUITag then downToolBar:showDownToolBar(downUITag.tag_none)end
end
-- Original card-selection page, with an isolated local transaction on confirm.
function U.openChallengeSelector(s,index,slot)
 if not s.live or s.busy or U.selector then return false end
 local profile=W.profile(Offline,s.key);local team=profile.challengeTeams[index]or{members={},leader=0}
 local isLeader=slot==1
 if not isLeader and (not team.leader or team.leader==0)then messagebox:create1('提示','请先设置队长');return false end
 local other={};for i=1,3 do local t=profile.challengeTeams[i];if i~=index and t then for _,m in ipairs(t.members)do
  local c=Offline.find(m.instID);if c then other[c.resID%1000]=true end
 end end end
 local allowed={};for _,c in ipairs(Offline.state.cards)do local h=card_hero_desc[c.resID];if h and(h.Type==1 or h.Type==2)then allowed[c.instID]=true end end
 local proxy={teammemberList={},teamleaderPos=1}
 for i=1,5 do proxy.teammemberList[i]=INVALID_CARD_INST_ID end
 for i,m in ipairs(team.members)do proxy.teammemberList[i]=m.instID;if m.instID==team.leader then proxy.teamleaderPos=i end end
 function proxy:GetLeader()return team.leader and team.leader~=0 and team.leader or INVALID_CARD_INST_ID end
 function proxy:GetLeaderCard()return CardLogic:GetCard(self:GetLeader())end
 function proxy:IsTeamLeader(id)return id==self:GetLeader()end
 function proxy:IsInTeam(id)for _,m in ipairs(team.members)do if m.instID==id then return true end end;return false end
 function proxy:GetCurrentCost()local n=0;for _,m in ipairs(team.members)do local c=Offline.find(m.instID);local h=c and card_hero_desc[c.resID];if h then n=n+(h.NeedReput or 0)end end;return n end
 U.selector={session=s,index=index,leaderMode=isLeader,allowed=allowed,other=other,team=W.copy(team),proxy=proxy,revision=profile.revision}
 s.layer:setVisible(false)
 local reason=isLeader and CardSelectReason.Challenge_TeamLeader or CardSelectReason.Challenge_TeamMember
 local ok,why=pcall(CardSelectLayer.ShowCardSelectPage,reason,g_tagLocalWarLayer)
 if not ok or why==false then
  pcall(CardSelectLayer.releaseLayer);U.finishChallengeSelector(nil)
  err(not ok and why or '选卡界面无法打开，请重试')
  return false
 end
 if downToolBar and downUITag then downToolBar:showDownToolBar(downUITag.tag_confirmselect)end
 return true
end
function U.challengeOtherTeam(instid)
 local ctx=U.selector;if not ctx then return nil end
 local c=Offline.find(instid);return c and not not ctx.other[c.resID%1000] or false
end
function U.finishChallengeSelector(selection)
 local ctx=U.selector;if not ctx then return false end;U.selector=nil
 local s=ctx.session;if not s.live or U.session~=s then return true end
 s.layer:setVisible(true);g_runscenename=g_tagLocalWarLayer;g_prescenename=g_tagGangfightEntranceLayer
 if selection then
  local team=ctx.team
  if ctx.leaderMode then
   local id=selection[1]
   if id then
    if not ctx.allowed[id]or not Offline.find(id)then err('卡牌不可用于此阵容');s.draw();return true end
    local present=false;for _,m in ipairs(team.members)do if m.instID==id then present=true end end
    if not present then
     local old=team.leader;local replaced=false
     for _,m in ipairs(team.members)do if m.instID==old then m.instID=id;replaced=true;break end end
     if not replaced then team.members[#team.members+1]={instID=id,arrayPos=1}end
    end
    team.leader=id
   end
  else
   local keep={};for _,id in ipairs(selection)do keep[id]=true end;keep[team.leader]=true
   local members={};local positions={}
   for _,m in ipairs(team.members)do if keep[m.instID]then members[#members+1]=m;positions[m.arrayPos]=true;keep[m.instID]=nil end end
   for _,id in ipairs(selection)do if keep[id]then
    if not ctx.allowed[id]or not Offline.find(id)then err('卡牌不可用于此阵容');s.draw();return true end
    local pos=1;while positions[pos]do pos=pos+1 end;positions[pos]=true;members[#members+1]={instID=id,arrayPos=pos};keep[id]=nil
   end end
   team.members=members
  end
  if #team.members>0 then invoke(s,function()return W.setChallengeTeam(Offline,ctx.index,team,ctx.revision,s.key)end)else s.draw()end
 else s.draw()end
 return true
end
local function drawRoster(s,parent,v)
 local challenge=tournament(s.key);if challenge and not s.pick then return drawChallengeRoster(s,parent,v)end
 local guild=R.mode(s.key).guild;local maxTeams=challenge and 3 or (guild and require('offline/GuildRelay').limit(s.selected) or 1)
 local teamIndex=math.min(s.teamIndex or 1,maxTeams)
 local current=challenge and (v.challengeTeams[teamIndex] or {members={},leader=0}) or (guild and (v.guildTeams[teamIndex]or {members={},leader=0})or v.team)
 local function saveTeam(value)
  if challenge then return W.setChallengeTeam(Offline,teamIndex,value,nil,s.key) end
  if guild then return W.setGuildTeam(Offline,s.key,teamIndex,value)end
  return W.setTeam(Offline,s.key,value)
 end
 text(parent,(challenge or guild) and ('参战阵容 '..teamIndex..'/'..maxTeams..' · 点击队员更换') or '活动阵容 · 点击队员更换',0,235,23)
 if (challenge or guild) and not s.pick then
  arrow(parent,'leftpage.png',-180,190,function()s.teamIndex=math.max(1,teamIndex-1);s.draw()end,teamIndex>1)
  arrow(parent,'rightpage.png',180,190,function()s.teamIndex=math.min(maxTeams,teamIndex+1);s.draw()end,teamIndex<maxTeams)
 end
 local function name(id)local c=Offline.find(id);return c and card_hero_desc[c.resID].Name or '失效卡牌'end
 if s.pick then
  local back=CCControlButton:create(CCLabelTTF:create('返回','Helvetica',20),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'));back:setPreferredSize(CCSizeMake(100,45));back:setPosition(ccp(0,-300));back:setTouchPriority(-150);back:addHandleOfControlEvent(function()s.pick=nil;s.draw()end,CCControlEventTouchUpInside);parent:addChild(back)
  local used={};for i,m in ipairs(current.members)do if i~=s.pick then used[m.instID]=true end end
  local other={};if challenge then for i=1,3 do if i~=teamIndex then
   local t=v.challengeTeams[i];if t then for _,m in ipairs(t.members)do local c=Offline.find(m.instID);if c then other[c.resID%1000]=true end end end
  end end end
  if challenge then for i,m in ipairs(current.members)do if i~=s.pick then local c=Offline.find(m.instID);if c then other[c.resID%1000]=true end end end end
  local otherInstance={};if guild then for i=1,5 do if i~=teamIndex then local t=v.guildTeams[i];if t then for _,m in ipairs(t.members)do otherInstance[m.instID]=true end end end end end
  local pool={};for _,c in ipairs(Offline.state.cards)do local h=card_hero_desc[c.resID]
   if h and(h.Type==1 or h.Type==2)and not used[c.instID]and not other[c.resID%1000]and not otherInstance[c.instID]then pool[#pool+1]=c end
  end
  table.sort(pool,function(a,b)if a.level~=b.level then return a.level>b.level end;return a.instID<b.instID end)
  local selectable={};if s.pick>1 and current.members[s.pick]then selectable[#selectable+1]={remove=true}end
  for _,c in ipairs(pool)do selectable[#selectable+1]=c end
  local pages=math.max(1,math.ceil(#selectable/3));s.page=math.min(s.page,pages)
  for index=(s.page-1)*3+1,math.min(#selectable,s.page*3)do
   local card=selectable[index];local row,o=cell(s,'gangfight_rank_cell',index)
   row:setPosition(ccp(-278,115-((index-1)%3)*145));parent:addChild(row)
   set(o,'lblName',card.remove and '移除此位置' or(name(card.instID)..'  Lv'..card.level))
   set(o,'lblRanking','');set(o,'lblGuild','');set(o,'lblInfo','');set(o,'lblValue','')
   visible(o.spVipIcon,false);visible(o.spValue,false);visible(o.spHeadIcon,false)
   if not card.remove then local h=card_hero_desc[card.resID]
    local icon=CommonFunc:GetCardImage({iResID=card.resID,eCardSizeType=CardSizeType.Head,withShader=false,
     withLv=true,lv=card.level,StrenLevel=h.StrenLevel,withMark=true})
    if icon then icon:setPosition(ccp(90,67));row:addChild(icon)end
   end
   local hit=CCControlButton:create(CCLabelTTF:create('','Helvetica',1),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
   hit:setOpacity(0);hit:setPreferredSize(CCSizeMake(550,138));hit:setPosition(ccp(280,72));hit:setTouchPriority(-150)
   hit:addHandleOfControlEvent(function()
    local team=W.copy(current)
    if card.remove then
     table.remove(team.members,s.pick);for n,m in ipairs(team.members)do m.arrayPos=n end
    else team.members[s.pick]={instID=card.instID,arrayPos=s.pick}end
    local valid=false;for _,m in ipairs(team.members)do if m.instID==team.leader then valid=true end end
    if not valid then team.leader=team.members[1] and team.members[1].instID or 0 end
    invoke(s,function()return saveTeam(team)end,function()s.pick=nil end)
   end,CCControlEventTouchUpInside);row:addChild(hit)
  end
  arrow(parent,'leftpage.png',-180,-250,function()s.page=math.max(1,s.page-1);s.draw()end,s.page>1)
  text(parent,s.page..'/'..pages,0,-250,20)
  arrow(parent,'rightpage.png',180,-250,function()s.page=math.min(pages,s.page+1);s.draw()end,s.page<pages)
 else
  local node,o=cell(s,'gangfight_array_item',1);node:setPosition(ccp(-278,10));parent:addChild(node)
  set(o,'lblTitle',(challenge or guild) and ('参战阵容 '..teamIndex) or '进攻阵容 1')
  local ok,bp=pcall(require('offline/BattlePower').calculate,Offline.state,current.members,current.leader)
  set(o,'lblTeamBp',ok and bp or '—');visible(o.btnChangeOrder,false)
  for i=1,5 do local slot=i;local m=current.members[i];local head=o['nodeHead'..i]
   visible(o['spSelectMember'..i],not m)
   if m and head then local c=Offline.find(m.instID);local h=c and card_hero_desc[c.resID]
    if h then
     local icon=CommonFunc:GetCardImage({iResID=c.resID,eCardSizeType=CardSizeType.Head,withShader=false,
      withLv=true,lv=c.level,StrenLevel=h.StrenLevel,withMark=true})
     if icon then head:addChild(icon)end
    end
   end
   local b=o['btnSelectMember'..i]
   if b then
    b:setEnabled(i<=#current.members+1)
    on(o,'btnSelectMember'..i,function()s.pick=slot;s.page=1;s.draw()end)
   end
  end
  on(o,'btnChangeArray',function()
   messagebox:create4('调整阵容','点击角色头像可更换卡牌。是否使用主页阵容？',function()
    invoke(s,function()return saveTeam({members=W.copy(Offline.state.team),leader=Offline.state.leader})end)
   end)
  end)
  if s.key=='world' then
   local save=CCControlButton:create(CCLabelTTF:create('保存阵容','Helvetica',22),
    CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
   save:setPreferredSize(CCSizeMake(160,48));save:setPosition(ccp(0,-185));save:setTouchPriority(-150)
   save:addHandleOfControlEvent(function()
    invoke(s,function()return saveTeam(current)end,function()s.custom=nil end)
   end,CCControlEventTouchUpInside);parent:addChild(save)
  end
 end
end
-- Original rank/record/report cells. The owner names are private per draw;
-- cleanup occurs after removing their nodes, so CCB outlet cleanup stays safe.
local function clearCells(s)
 for _,name in ipairs(s.cellOwners or{})do ccb[name]=nil end
 s.cellOwners={}
end
cell=function(s,file,index)
 s.cellSerial=(s.cellSerial or 0)+1
 local name='LocalWarCell'..s.cellSerial
 local owner={OnBtnDetailClicked=function()end,onBtnSelectMemberClicked=function()end};ccb[name]=owner
 local ok,node=pcall(CCBReaderLoad,file..'.ccbi',CCBProxy:create(),true,name)
 if not ok or not node then ccb[name]=nil;error(node or('原版列表项加载失败：'..file))end
 s.cellOwners[#s.cellOwners+1]=name
 return node,owner
end
local challengeBotPower
series=function(s,record)
 if s.busy or P.busy()then return end
 closeModal(s)
 local node,t,restore=native('common_fightreport_detail','FightReportDetailLayer',{})
 s.modal=node;s.modalRestore=restore
 node:registerScriptTouchHandler(function()return true end,false,-290,true);node:setTouchEnabled(true)
 set(t,'lblResult',(record.name or '对手')..(record.won and ' · 总比分获胜' or ' · 总比分失利'))
 on(t,'btnClose',function()closeModal(s)end,-302)
 local parent=assert(t.layerDetail,'原版战报详情缺少列表容器')
 local height=math.max(265,#record.matches*80);local content=CCLayer:create();content:setAnchorPoint(ccp(0,0));content:setContentSize(CCSizeMake(555,height))
 local scroll=CCScrollView:create();scroll:setViewSize(CCSizeMake(555,265));scroll:setContainer(content);scroll:setPosition(ccp(-270,-130))
 scroll:setDirection(kCCScrollViewDirectionVertical);scroll:setTouchEnabled(true);scroll:setTouchPriority(-303);scroll:setContentOffset(ccp(0,265-height));parent:addChild(scroll)
 for i,battle in ipairs(record.matches)do
  local row,o=cell(s,'common_fightreport_detail_cell',i)
  row:setPosition(ccp(5,height-i*80));content:addChild(row)
  set(o,'lblRound','第'..i..'局')
  set(o,'lblWinnerName',battle.challengeTie and '伤害相同 · 平局' or (battle.winnerCamp==0 and (record.playerName or Offline.state.role.name or '我方') or record.name))
  on(o,'btnVedio',function()
   local r={mode=record.mode,returnMode='war',ticket=record.ticket,seriesTicket=record.ticket,seriesIndex=i,
    target=record.target,name=record.name,playerName=record.playerName,ratingBefore=0,reward=0,awards={},won=battle.winnerCamp==0 and not battle.challengeTie,battle=battle}
   closeModal(s);P.play(r,function()return s.live and U.session==s end)
  end,-304)
 end
 GetMainScene():addChild(node,g_order_thirdlayer or 300)
end
function U.openSeries(ticket)
 local s=U.session;if not s then return end
 local record=W.replay(Offline,s.key,ticket);if record and record.matches then series(s,record)end
end
local function powerRanks(s,v)
 local B=require('offline/BattlePower');local rows={}
 if tournament(s.key) and v.bracket then
  local spectator=v.bracket.spectator
  if not spectator then
   local total=0;local valid=true
   if s.key=='putian'then total=v.bracket.entrants['0'].power or 0 else
   for i=1,3 do local t=v.challengeTeams[i];if t and #t.members>0 then local ok,p=pcall(teamPower,Offline.state,t,s.key);if ok then total=total+p else valid=false end end end
   end
   rows[#rows+1]={name=Offline.state.role.name or '我方',score=valid and total or nil,self=true}
  end
  local key=s.key..':'..v.round..':'..v.bracket.entrants['1'].seed
  if not challengeBotPower or challengeBotPower.key~=key then
   local bots={};for id=1,(spectator and 32 or 31)do local ok,p=pcall(require('offline/ChallengeBracket').power,Offline,v,id);bots[#bots+1]={name=v.bracket.entrants[tostring(id)].name,score=ok and p or nil};Work.check('war-power-rank',true)end
   challengeBotPower={key=key,rows=bots}
  end
  for _,bot in ipairs(challengeBotPower.rows)do rows[#rows+1]=bot end
 else
  local ok,power=pcall(B.calculate,Offline.state,v.team.members,v.team.leader)
  rows[#rows+1]={name=Offline.state.role.name or '我方',score=ok and power or nil,self=true}
  local source=require('offline/MaxBot').state(Offline);local pool={}
  for _,c in ipairs(source.cards)do if require('offline/LocalArena').botEligible(c)then pool[#pool+1]=c end end
  for i=1,(tournament(s.key) and 31 or 5)do
   local lineup=require('offline/ArenaBotTeams').build(pool,1,i);local state={};for k,x in pairs(source)do state[k]=x end;state.cards=lineup.cards
   local success,value=pcall(B.calculate,state,lineup.members,lineup.leader)
   rows[#rows+1]={name=tournament(s.key) and R.challengeNames[i]or '天宫试炼者'..i,score=success and value or nil}
   Work.check('war-power-rank',true)
  end
 end
 table.sort(rows,function(a,b)if (a.score or -1)==(b.score or -1)then return a.name<b.name end;return(a.score or -1)>(b.score or -1)end)
 return rows
end
local function showPowerRank(s,index)
 if s.busy then return end
 local profile=W.profile(Offline,s.key)
 local function selectPower()
  s.tab=index;s.rankTab='power';s.custom=nil;s.page=1;s.subButton=nil
 end
 if s.powerCache and s.powerCache.revision==profile.revision then
  selectPower();s.draw();return
 end
 invoke(s,function()return powerRanks(s,profile)end,function(rows)
  s.powerCache={revision=profile.revision,rows=rows}
  selectPower()
 end)
end
local function drawList(s,parent,v,kind)
 local t=s.binding
 local power=kind=='rank'and((tournament(s.key)and s.rankTab=='power')or(s.key=='camp'and s.tab==2))
 local rows=kind=='rank'and(power and (s.powerCache and s.powerCache.rows or {})or W.rank(Offline,s.key))or v.reports
 if tournament(s.key) and kind=='log' and s.reportTab=='mine'then local mine={};for _,r in ipairs(rows)do if r.selfReport~=false then mine[#mine+1]=r end end;rows=mine end
 if power and tournament(s.key)and s.rankBinding then
  for _,r in ipairs(rows)do if r.self then set(s.rankBinding,'scorePower',r.score or '—');break end end
 end
 local buttons={'btnTopRank','btnSubRank','btnKillRank','btnDeadRank','btnScoreRank','btnRecordReport','btnRecordEvent','btnGangfightReport','btnGangfightEvent','btnGangfightAllReport','btnGangfightMyReport','btnAllReport','btnMyReport'}
 local default
 if kind=='rank'then default=s.key=='world'and 'btnKillRank' or(s.key=='guild' or s.key=='worldguild')and 'btnTopRank' or nil
 elseif kind=='log'then
  if s.tab==3 and s.key=='guild'then default='btnGangfightReport'
  elseif s.tab==3 and s.key=='worldguild'then default='btnRecordReport'
  elseif s.tab==4 and s.key=='guild'then default='btnGangfightAllReport'
  else default='btnAllReport'end
 end
 local active=s.subButton or default
 for _,name in ipairs(buttons)do if t[name]then t[name]:setEnabled(name~=active)end end
 local file,height
 if kind=='rank'then
  file=({guild='gangfight_rank_cell',worldguild='gangfight_rank_cell',camp='campfight_rank_item',world='worldfight_rank_item',challenge='challenge_rank_item',putian='challenge_rank_item'})[s.key]
  height=tournament(s.key)and 108 or 144
 elseif s.tab==3 and(s.key=='guild'or s.key=='worldguild')then file='gangfight_record_report_cell';height=108
 elseif s.tab==3 and s.key=='world'then file='worldfight_record_item';height=164
 else file='challenge_arena_report_cell';height=80 end
 set(t,'lblMyScore','我的积分：'..v.score);set(t,'lblMyRank','本机战局')
 set(t,'lblBpRank','本机战局');set(t,'lblScoreRank','本机战局');set(t,'lblMyGuildRank','本机战局')
 set(t,'lblPage','1/1');set(t,'lblCount','数量：'..#rows);visible(t.nodePage,true)
 visible(t.spPrePage,false);visible(t.spNextPage,false)
 if #rows==0 then text(parent,kind=='rank'and '暂无排名'or '暂无战报',0,130,22);return end
 local cells={}
 local function updateRow(entry,i)
  local row=rows[i];local node,o=entry.node,entry.binding
  entry.row=row
  if kind=='rank'then
   set(o,'lblName',row.name..(row.self and '（我方）'or ''));set(o,'lblRanking',i)
   set(o,'lblGuild','');set(o,'lblOther','');set(o,'lblServer','');set(o,'lblGuildInfo','')
   set(o,'lblInfo',row.self and('胜 '..v.wins..' 负 '..v.losses)or '本机战局')
   local amount=(power and '战力：'or '积分：')..tostring(row.score or '—')
   set(o,'lblValue',amount);set(o,'score',amount)
   visible(o.spVipIcon,false);visible(o.spValue,false)
  elseif file=='gangfight_record_report_cell'then
   local d=R.target(s.key,row.target);set(o,'lblCityName',d.name)
   set(o,'lblGuildA','我方');set(o,'lblGuildB',d.name..'守军')
   set(o,'lblGuildWin',row.won and '我方获胜'or '守军获胜');visible(o.spWin,row.won);visible(o.spWinLost,not row.won)
  elseif file=='worldfight_record_item'then
   set(o,'lblStar',R.target(s.key,row.target).tier);set(o,'lblBattleType','单机战场')
   set(o,'lblVictory',row.won and '胜利'or '失利')
   set(o,'team1','我方');set(o,'Server1','1区');set(o,'GangName1',R.target(s.key,row.target).name);set(o,'GangScore1',row.score)
   visible(o.secondNode,false);visible(o.thirdNode,false);visible(o.btnAward,false)
  else
   local contentText=os.date('%m-%d %H:%M',row.time)..'  '..R.target(s.key,row.target).name..(row.won and ' 胜利'or ' 失利')
   if tournament(s.key) and row.playerName then contentText=contentText..'\n'..row.playerName..' VS '..row.name end
   if not entry.caption then
    local n=CCLabelTTF:create('','Helvetica',18)
    n:setDimensions(CCSizeMake(430,70));n:setAnchorPoint(ccp(0,0.5));n:setPosition(ccp(20,40));node:addChild(n)
    entry.caption=n
    on(o,'btnDetail',function()
     local current=entry.row;local last=W.replay(Offline,s.key,current.ticket)
     if last and last.ticket==current.ticket then replay(s,last)
     else messagebox:create1('战报',R.rewardText(current.awards)..'\n第'..current.round..'战局 · 连胜'..current.streak)end
    end,g_Priority_FirstLayer_List_Button or -136)
   end
   entry.caption:setString(contentText)
  end
 end
 local function listEvent(event,_,index,recycled)
  if event=='numberOfCells'then return #rows end
  if event=='cellSize'then return CCSizeMake(586,height)end
  if event~='cellAtIndex'then return end
  local item=recycled or CCTableViewCell:create()
  local entry=cells[item]
  if not entry then
   if recycled then item:removeAllChildrenWithCleanup(true)end
   local node,binding=cell(s,file,index+1);item:addChild(node)
   entry={node=node,binding=binding};cells[item]=entry
  end
  updateRow(entry,index+1)
  return item
 end
 local list=CreateTableView2({width=586,height=kind=='rank'and 475 or 510},
  {x=-293,y=-270},ScrossBarFileName,listEvent)
 parent:addChild(list);list:setTouchEnabled(true);list:setTouchPriority(g_Priority_FirstLayer_List or -134)
 FlipCell(NextPage,list,#rows)
 s.scroll=list
end
local function worldCity(s,id)
 if s.busy then return end
 closeModal(s);s.selected=id
 local d=W.preview(Offline,'world',id);local v=W.profile(Offline,'world')
 local callbacks={}
 callbacks.onAssaultClicked=function()if d.reachable then attack(s,id)end end
 local activity=W.worldActivity(Offline)
 callbacks.onMoveClicked=function()
  invoke(s,function()return W.moveWorld(Offline,id,v.revision)end,function()closeModal(s)end)
 end
 local function station(active)
  invoke(s,function()return W.stationWorld(Offline,id,active,v.revision)end,function()closeModal(s)end)
 end
 callbacks.onGarrisonClicked=function()station(true)end
 callbacks.onCancelGarrisonClicked=function()station(false)end
 callbacks.onArmyMemberClicked=function()end
 callbacks.onAtkUnExpectClicked=function()end
 local node,t,restore=native('worldfight_city_layer','WorldFightCityLayer',callbacks)
 s.modal=node;s.modalRestore=restore
 node:registerScriptTouchHandler(function(event)if event=='began'then closeModal(s)end;return true end,false,-190,true);node:setTouchEnabled(true)
 set(t,'title',d.name);set(t,'guildName',d.owner>0 and({'仙族','魔族','人族'})[d.owner]or '中立')
 set(t,'srvName','单机战场');set(t,'cityInfo','胜利：'..R.rewardText(d.win)..'\n失利：'..R.rewardText(d.loss))
 set(t,'lblAtkTimeInfo',d.reachable and '可出战'or '仅能进攻相邻据点')
 local friendly=d.owner==v.camp
 visible(t.nodeSelfCity,friendly);visible(t.nodeEnemyCity,not friendly);visible(t.btnAtkUnExpect,false)
 visible(t.btnMove,friendly and activity.city~=id)
 visible(t.btnGarrison,friendly and activity.city==id and not activity.stationed)
 visible(t.btnCancelGarrison,friendly and activity.city==id and activity.stationed)
 for _,control in pairs({t.btnMove,t.btnGarrison,t.btnCancelGarrison})do control:setTouchPriority(-200)end
 visible(t.lblAtkUnExpectTimeInfo,false);visible(t.lblAtkUnExpectDiamond,false)
 visible(t.btnArmyNumber,false);visible(t.lblDefNum,false);visible(t.lblDefDesc,false)
 if t.btnAssault then t.btnAssault:setTouchPriority(-200);t.btnAssault:setEnabled(d.reachable)end
 s.layer:addChild(node,100)
end
-- The bracket and guild battlefield use the original full-screen CCB artwork.
-- The local account remains the only human competitor; no remote server is read.
local function fullPage(s,outerFile,outerDoc,innerFile,innerDoc,callbacks)
 local outer,outerUI,outerRestore=native(outerFile,outerDoc,{})
 s.fieldRestore={outerRestore}
 assert(outerUI.uiLayer,'原版战场缺少界面层')
 local inner,innerUI,innerRestore=native(innerFile,innerDoc,callbacks)
 s.fieldRestore[2]=innerRestore;outerUI.uiLayer:addChild(inner)
 -- These are full-scene CCBs: cover the main scene and its top/bottom bars.
 local screen=CCLayerColor:create(ccc4(0,0,0,255));screen:setContentSize(g_WinSize)
 screen:addChild(outer)
 screen:registerScriptTouchHandler(function()return true end,false,-145,true);screen:setTouchEnabled(true)
 s.fieldRoot=screen
 GetMainScene():addChild(screen,g_order_secondlayer or 200)
 return outerUI,innerUI
end
local function invisibleHit(parent,x,y,w,h,fn,priority)
 local n=CCControlButton:create(CCLabelTTF:create('','Helvetica',1),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
 n:setOpacity(0);n:setPreferredSize(CCSizeMake(w,h));n:setPosition(ccp(x,y));n:setTouchPriority(priority or -150)
 n:addHandleOfControlEvent(fn,CCControlEventTouchUpInside);parent:addChild(n);return n
end
local function bracket(s,v)
 local cb={OnBtnExitClick=function()s.custom=nil;s.draw()end,
  OnBtnReportClick=function()s.custom=nil;s.tab=3;s.draw()end,
  OnBtnGuideClick=function()showRules(s)end}
 local _,ui=fullPage(s,'challenge_arena_ui','ChallengeArenaUI','challenge_arena_layer','ChallengeArenaLayer',cb);s.battleUI=ui
 local b=assert(v.bracket,'请先进入本届赛场')
 local function name(id)
  local e=id~=nil and b.entrants[tostring(id)]
  return e and e.name or (v.ended and '轮空' or '待定')
 end
 local function compete()
  if v.ended then return end
  if b.spectator or v.eliminated or not require('offline/ChallengeBracket').opponentID(v) then
   return invoke(s,function()return W.advanceChallenge(Offline,s.key)end,function(r)
    if r.cheerReceipt then messagebox:create1('助威奖励','功勋×'..r.cheerReceipt.num..'，已到账')end
   end)
  end
  return attack(s,v.stage or 1,'bracket')
 end
 set(ui,'status',v.ended and ('冠军：'..name(b.champion)) or R.target('challenge',v.stage or 1).name)
 set(ui,'lefttime','')
 local msg=v.ended and '本届已结束，返回可报名或观战新一届' or ((b.spectator or v.eliminated) and '点击任意选手头像推进本轮' or '点击自己的头像出战 · 三局两胜')
 if b.spectator and b.stage==3 then msg=v.cheer and ('已助威：'..name(v.cheer)..'，点击头像推进八强赛') or '可助威一位八强；点击头像推进比赛' end
 set(ui,'msg',msg)
 for _,key in ipairs({'btnExit','btnReport','btnGuide'})do if ui[key]then ui[key]:setTouchPriority(-150)end end
 local championship=s.bracketTab=='champion' or (not s.bracketTab and b.stage>=3)
 visible(ui.gpStageNormal,championship);visible(ui.gpStageHighlight,not championship)
 visible(ui.championshipNormal,not championship);visible(ui.championshipHighlight,championship)
 invisibleHit(ui.topNode,-153,-31,300,60,function()s.bracketTab='group';s.draw()end)
 invisibleHit(ui.topNode,158,-31,300,60,function()s.bracketTab='champion';s.draw()end)
 local function textPlayer(parent,id,showPower,promoted,round)
  local node,o=cell(s,showPower and 'challenge_arena_player_photo' or 'challenge_arena_player_nophoto',1);parent:addChild(node)
  if showPower then
   set(o,'name',name(id));set(o,'rank','4强');set(o,'power','');set(o,'encourage_var',v.cheer==id and 1 or 0)
   visible(o.rank,promoted);visible(o.champion,v.ended and id~=nil and id==b.champion);visible(o.empty,false)
   local failed=false
   if id~=nil and b.rounds[round+1] then failed=true;for _,winner in ipairs(b.rounds[round+1])do if winner==id then failed=false end end end
   visible(o.failed,failed)
   local cheer=b.spectator and b.stage==3 and round==3 and id~=nil and not v.ended
   visible(o.btnEncourage,cheer);visible(o.encourageIcon,cheer);visible(o.encourage_var,cheer)
   if cheer then
    o.btnEncourage:setEnabled(not v.cheer)
    on(o,'btnEncourage',function()invoke(s,function()return W.cheerChallenge(Offline,id,s.key)end)end,-158)
   end
  else
   visible(o.bk16,promoted);visible(o.name16,promoted);visible(o.bk32,not promoted);visible(o.name32,not promoted);visible(o.winTitle,promoted);set(o,'name16',name(id));set(o,'name32',name(id))
  end
  if id~=nil and not v.ended and (id==0 or b.spectator or v.eliminated)then invisibleHit(node,0,0,showPower and 90 or 150,showPower and 100 or 36,compete,-155)end
  return o
 end
 local steps={}
 if championship then
  local eight=b.rounds[3]or{};local four=b.rounds[4]or{}
  for i=1,4 do local i=i;steps[#steps+1]=function()
   local up=i<=2;local group,g=cell(s,up and 'challenge_champion_group_verup' or 'challenge_champion_group_verdown',i)
   local marker=up and ui.chLeftUpNode or ui.chLeftDownNode;local sign=i%2==1 and 1 or -1
   group:setPosition(ccp(marker:getPositionX()*sign,marker:getPositionY()));ui.stageLayer:addChild(group)
   visible(g.leftline,false);visible(g.rightline,false)
   for j=1,2 do textPlayer(j==1 and g.leftNode or g.rightNode,eight[(i-1)*2+j],true,false,3)end
  end end
  for i=1,2 do local i=i;steps[#steps+1]=function()
   local group,g=cell(s,i==1 and 'challenge_champion_group_horup'or'challenge_champion_group_hordown',i)
   local marker=i==1 and ui.upNode or ui.downNode
   group:setPosition(ccp(marker:getPositionX(),marker:getPositionY()));ui.stageLayer:addChild(group)
   visible(g.leftline,false);visible(g.rightline,false)
   textPlayer(g.leftNode,four[(i-1)*2+1],true,true,4);textPlayer(g.rightNode,four[(i-1)*2+2],true,true,4)
  end end
  steps[#steps+1]=function()textPlayer(ui.championNode,b.champion,true,false,5)end
 else
  local start=b.rounds[1]or{};local eight=b.rounds[3]or{}
  for i=1,8 do local i=i;local function drawGroup()
   local left=i<=4;local group,g=cell(s,left and 'challenge_arena_group_left'or'challenge_arena_group_right',i)
   local index=(i-1)%4;local x=ui.normalStartNode:getPositionX();local y=ui.normalStartNode:getPositionY()-index*192
   group:setPosition(ccp(left and x or -x-10,y));ui.stageLayer:addChild(group)
   local sixteen=b.rounds[2]or{}
   for j=1,4 do
    local id=start[(i-1)*4+j];local promoted=false
    if id~=nil then for _,winner in ipairs(sixteen)do if winner==id then promoted=true;break end end end
    visible(g['line'..j],id~=nil and eight[i]~=nil and id==eight[i])
    textPlayer(g['node'..j],id,false,promoted,1)
   end
   textPlayer(g.nodeWinner,eight[i],true,false,3)
  end
  local own=false
  for slot=1,4 do if start[(i-1)*4+slot]==0 then own=true;break end end
  if own then table.insert(steps,1,drawGroup)else steps[#steps+1]=drawGroup end
  end
 end
 buildOverFrames(s,steps)
end
local function guildField(s,v)
 local cb={}
 cb.onExitClicked=function()invoke(s,function()return W.leaveGuild(Offline,s.key)end,function()s.custom=nil end)end
 cb.onFightInfoClicked=function()invoke(s,function()return W.leaveGuild(Offline,s.key)end,function()s.custom=nil;s.tab=4 end)end
 cb.onEnergizeClicked=function()showRules(s)end
 cb.onAutoClicked=function()messagebox:create1('提示','点击下方任意传送阵出战；单机每场按实际胜负结算。')end
 cb.onCancelAutoClicked=cb.onAutoClicked;cb.onNormalAutoClicked=cb.onAutoClicked;cb.onTBAutoClicked=cb.onAutoClicked
 local outer,ui=fullPage(s,'gangfight_battle_ui','GangFightUI','gangfight_battle_layer','GangFightLayer',cb);s.battleUI=ui
 local label=R.target(s.key,s.selected).name
 set(ui,'leftTime','随时开战 · 次数不限');set(ui,'entryTips','点击下方传送阵出战')
 set(ui,'selfGuildName',Offline.state.localGuild and Offline.state.localGuild.name or '我方')
 set(ui,'enemyGuildName',label..'守军');set(ui,'selfActorNum','1人参战');set(ui,'enemyActorNum','1人参战')
 set(ui,'selfGuildPoint',v.score);set(ui,'enemyGuildPoint',0);set(ui,'selfGuildMemScore',v.wins);set(ui,'enemyGuildMemScore',v.losses)
 visible(ui.btnAuto,false);visible(ui.btnCancelAuto,false);visible(ui.btnNormalAuto,false);visible(ui.btnTBAuto,false)
 local avatar=outer.avatarLayer;assert(avatar,'原版帮派战缺少战场层')
 avatar:setPosition(ccp(avatar:getPositionX()+10,avatar:getPositionY()+50))
 local roadX={-180,-10,160}
 local steps={}
 for lane=1,3 do
  local x=roadX[lane]
  for side=-1,1,2 do
   local ringX,ringY=x+side*55,side*320
   local ring=CCSprite:create('H2EffectCcbRes/BangZhan/born/chusheng_05.png')
   if ring then ring:setPosition(ccp(ringX,ringY));avatar:addChild(ring,35)end
  end
  text(avatar,'出战',x-55,-353,18)
  invisibleHit(avatar,x-55,-320,120,100,function()attack(s,s.selected,'guildfield')end,-150)
 end
 -- Keep the entry controls responsive while decorative marchers load, at
 -- most one per side of each road. Score updates retain the same scene.
 steps[1]=function()
  if UIUtil and UIUtil.LoadGangFightUIRes then UIUtil:LoadGangFightUIRes()end
 end
 local actorFiles={'ccbi/gangfight_actor_zhubajie.ccbi','ccbi/gangfight_actor_wukong.ccbi',
  'ccbi/gangfight_actor_rulai.ccbi','ccbi/gangfight_actor_guanyin.ccbi',
  'ccbi/gangfight_actor_changer.ccbi','ccbi/gangfight_actor_longnv.ccbi'}
 for lane=1,3 do for side=-1,1,2 do
  local index=(lane-1)*2+(side<0 and 1 or 2)
  local x=roadX[lane]+side*25
  local from,to=side*210,side*75
  steps[#steps+1]=function()
   local actor=CCBReaderLoad(actorFiles[index],CCBProxy:create(),false,'')
   if not actor then return end
   actor:setPosition(ccp(x,from));avatar:addChild(actor,40)
   text(actor,(from<0 and '友方队员' or '敌方队员')..index,35,0,14)
   local actions=CCArray:create()
   actions:addObject(CCMoveTo:create(4,ccp(x,to)))
   actions:addObject(CCMoveTo:create(4,ccp(x,from)))
   actor:runAction(CCRepeatForever:create(CCSequence:create(actions)))
  end
 end end
 buildOverFrames(s,steps)
 require('offline/GuildFieldPresentation').attach(s,avatar,ui)
 require('offline/GuildFieldPresentation').refresh(s,v)
end
local function updateMapCity(view,id,entry)
 local v=view.profile
 local city=world_fight_city[id]
 local region=math.floor(id/1000)
 local kind=city.CityType==0 and 'city_home' or city.CityType==1 and 'city_low' or 'city_high'
 local frame=id==4001 and 'center_city' or ({'god_','monster_','man_'})[region]..kind
 if city.CityType>0 then
  frame=frame..(v.owners[tostring(id)]==v.camp and ({'_god','_monster','_man'})[v.camp] or '_gray')
 end
 frame=frame..'.png'
 if not entry.sprite then
  entry.sprite=assert(CCSprite:createWithSpriteFrameName(frame),'城池图片缺失：'..frame)
  local xy=R.worldPositions[id]
  entry.sprite:setPosition(ccp(xy[1],xy[2]));view.map:addChild(entry.sprite,0)
 elseif entry.frame~=frame then
  local spriteFrame=CCSpriteFrameCache:sharedSpriteFrameCache():spriteFrameByName(frame)
  if spriteFrame then entry.sprite:setDisplayFrame(spriteFrame)end
 end
 entry.frame=frame
 local reachable=city.CityType>0 and W.worldReachable(v,id)
 if reachable and not entry.attack then
  local xy=R.worldPositions[id]
  entry.attack=text(view.map,'可攻',xy[1],xy[2]+38,16)
 end
 if entry.attack and entry.reachable~=reachable then visible(entry.attack,reachable)end
 entry.reachable=reachable
end
local function updateWorldMap(s,v)
 local view=s.mapView
 local previous=view.profile
 view.profile=v
 if not previous or previous.revision~=v.revision then
  for id,entry in pairs(view.cities)do updateMapCity(view,id,entry)end
 end
 local activity=W.worldActivity(Offline)
 view.activity=activity
 local xy=R.worldPositions[activity.city]
 if xy then view.marker:setPosition(ccp(xy[1],xy[2]-42))end
 visible(view.marker,xy~=nil)
 if previous and (previous.camp~=v.camp or previous.round~=v.round)then
  local base=R.worldPositions[v.camp*1000+1]
  view.scroll:setContentOffset(view.centered(base))
 end
 local ui=view.ui
 set(ui,'lblState',activity.participated and '已参战' or
  ('移动 '..activity.moves..'/3 次 · 驻守 '..math.floor(activity.seconds)..'/120 秒'))
 set(ui,'lbmSelfKill',v.wins);set(ui,'lbmMaxContinueKill',v.bestStreak)
 local counts={0,0,0}
 for _,owner in pairs(v.owners)do if owner>0 then counts[owner]=counts[owner]+1 end end
 set(ui,'lblGodScore',counts[1]);set(ui,'lblMonsterScore',counts[2]);set(ui,'lblManScore',counts[3])
end
local function worldMap(s,parent,v)
 UIUtil:LoadUIRes('map/worldfight/worldfight_cities.plist','map/worldfight/worldfight_cities.png')
 local width,height=g_WinSize.width,g_WinSize.height
 local scale=math.max(1,width/1280,height/1136)
 local mapWidth,mapHeight=1280*scale,1136*scale
 local content=CCLayer:create();content:setAnchorPoint(ccp(0,0));content:setContentSize(CCSizeMake(mapWidth,mapHeight))
 local map=CCNode:create();map:setScale(scale);content:addChild(map)
 local bg=assert(CCSprite:create('map/worldfight/worldfight_map.jpg'),'群雄逐鹿地图图片缺失')
 bg:setAnchorPoint(ccp(0,0));map:addChild(bg,-1)
 local scroll=CCScrollView:create();scroll:setViewSize(CCSizeMake(width,height));scroll:setContainer(content)
 scroll:setTouchEnabled(true);scroll:setDirection(kCCScrollViewDirectionBoth)
 scroll:setPosition(ccp(-width/2,-height*.43));scroll:setTouchPriority(-140)
 parent:addChild(scroll);s.scroll=scroll
 local function centered(xy)
  return ccp(math.min(0,math.max(-math.max(0,mapWidth-width),width/2-xy[1]*scale)),
   math.min(0,math.max(-math.max(0,mapHeight-height),height/2-xy[2]*scale)))
 end
 local hud,ui,restore=native('worldfight_map_ui','WorldFightMapLayer',{})
 s.mapHud=hud;s.mapHudRestore=restore
 local view={map=map,scroll=scroll,centered=centered,ui=ui,cities={},marker=text(map,'我方位置',0,0,16)}
 s.mapView=view
 set(ui,'lblBattleName','单机战场');set(ui,'lblLeftTime','随时开战')
 visible(ui.btnInspire,false);visible(ui.btnGarrisonPos,false);visible(ui.nodeArmyAppearTip,false);visible(ui.nodeArmyAppearCountDown,false)
 on(ui,'btnReturn',function()s.mapOffset=scroll:getContentOffset();s.custom=nil;s.draw()end,-150)
 on(ui,'btnBattleRank',function()s.mapOffset=scroll:getContentOffset();s.custom=nil;s.tab=2;s.draw()end,-150)
 on(ui,'btnBattleReport',function()s.mapOffset=scroll:getContentOffset();s.custom=nil;s.tab=4;s.draw()end,-150)
 on(ui,'btnSelfPos',function()
  local xy=R.worldPositions[view.activity.city]
  if xy then scroll:setContentOffset(centered(xy))end
 end,-150)
 s.layer:addChild(hud,50)
 updateWorldMap(s,v)
 local base=R.worldPositions[v.camp*1000+1]
 scroll:setContentOffset(s.mapOffset or centered(base))
 local function buildCity(id)
  local city=world_fight_city[id];local xy=R.worldPositions[id]
  local entry={};view.cities[id]=entry
  updateMapCity(view,id,entry)
  local hit=CCControlButton:create(CCLabelTTF:create('','Helvetica',18),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
  local size=entry.sprite:getContentSize()
  hit:setOpacity(0);hit:setPreferredSize(CCSizeMake(math.max(54,size.width),math.max(54,size.height)))
  hit:setPosition(ccp(xy[1],xy[2]));hit:setTouchPriority(-130)
  hit:addHandleOfControlEvent(function()s.mapDrag=scroll:getContentOffset()end,CCControlEventTouchDown)
  hit:addHandleOfControlEvent(function()
   if s.busy or not s.live then return end
   local delta=scroll:getContentOffset()
   if s.mapDrag and(math.abs(delta.x-s.mapDrag.x)>8 or math.abs(delta.y-s.mapDrag.y)>8)then return end
   if city.CityType>0 then worldCity(s,id);return end
   local current=view.profile
   local faction=city.CampID;local same=faction==current.camp
   if same and view.activity.city~=id then
    return invoke(s,function()return W.moveWorld(Offline,id,current.revision)end)
   end
   messagebox:create4(same and '新战局'or '切换阵营',same and '重置当前地图？资源与历史战绩保留。'or '切换阵营并开始新战局？资源与历史战绩保留。',function()
    enroll(s,faction,true,function()s.mapOffset=nil end)
   end)
  end,CCControlEventTouchUpInside)
  map:addChild(hit,2)
 end
 -- Build cities near the current viewport first, then fill the rest over
 -- successive frames. Later moves and occupation only update changed nodes.
 local visibleCenter=s.mapOffset and
  {(width/2-s.mapOffset.x)/scale,(height/2-s.mapOffset.y)/scale} or base
 local cities={}
 for id in pairs(world_fight_city)do
  local xy=R.worldPositions[id]
  cities[#cities+1]={id=id,distance=(xy[1]-visibleCenter[1])^2+(xy[2]-visibleCenter[2])^2}
 end
 table.sort(cities,function(a,b)return a.distance<b.distance end)
 local steps={}
 for i=1,#cities,5 do
  local first,last=i,math.min(i+4,#cities)
  steps[#steps+1]=function()for n=first,last do buildCity(cities[n].id)end end
 end
 buildOverFrames(s,steps)
end
local function drawField(s,parent,v)
 local t=s.binding;local key=s.key
 if key=='guild'or key=='worldguild'then
  set(t,'lblStateDesc1','随时开战 · 次数不限');set(t,'lblStateDesc2','点击城池查看战况和出战')
  set(t,'lblGongxun',require('offline/FeatureEconomy').points(Offline.state,card_cs_pb.POINTS_GUILDFIGHT))
  for id=2,9 do local b=t['btnCity'..id]
   if b then
    b:removeChildByTag(48180,true)
    if v.enrolled and v.owners[tostring(id)]==v.camp then
     local flag=CCSprite:create('image/gangfight/city/flag_signed.png')
     if flag then local size=b:getPreferredSize();flag:setPosition(ccp(size.width/2,size.height/2+25));b:addChild(flag,1,48180)end
    end
   end
  end
 elseif key=='camp'then
  set(t,'lblStateDesc','随时开战');set(t,'lblMyCampInfo',v.enrolled and(v.camp==1 and '青龙阵营'or '白虎阵营')or '点击报名选择阵营')
  set(t,'lblMyScore',v.score);set(t,'lblMyRank',v.enrolled and 1 or '-')
  set(t,'lblBp','已设置');set(t,'lblCampPoint',require('offline/FeatureEconomy').points(Offline.state,card_cs_pb.POINTS_CAMPFIGHT))
  set(t,'RuneOpenBoxNum',v.boxes);visible(t.btnSignUp,not v.enrolled);visible(t.btnEnterBattle,v.enrolled)
  text(parent,'当前对手：'..R.target('camp',s.selected).name,0,-105,22)
  arrow(parent,'leftpage.png',-180,-105,function()s.selected=math.max(1,s.selected-1);s.draw()end,s.selected>1)
  arrow(parent,'rightpage.png',180,-105,function()s.selected=math.min(4,s.selected+1);s.draw()end,s.selected<4)
  local switch=CCControlButton:create(CCLabelTTF:create('','Helvetica',1),CCScale9Sprite:createWithSpriteFrameName('btn_bk_yellow.png'))
  switch:setOpacity(0);switch:setPreferredSize(CCSizeMake(300,60));switch:setPosition(ccp(0,144));switch:setTouchPriority(-150)
  switch:addHandleOfControlEvent(function()chooseSide(s)end,CCControlEventTouchUpInside);parent:addChild(switch)
  if v.enrolled then set(t,'lblMyCampInfo',(v.camp==1 and '青龙阵营'or '白虎阵营')..' · 点击切换')end
 elseif key=='world'then
  visible(t.layerResult,false);visible(t.layerFight,true);visible(t.mainStar,false);visible(t.mainNum,false);visible(t.mainBattleTips,false)
  visible(t.btnSignUp,not v.enrolled);visible(t.btnEnterBattle,v.enrolled or not t.btnSignUp)
  local status=v.enrolled and '已报名 · 随时开战' or (v.worldTeamSaved and '阵容已保存 · 可报名' or '报名之前请先保存阵容')
  set(t,'mainBattleName','单机战场');set(t,'fightTime',status)
  local counts={0,0,0};for _,owner in pairs(v.owners)do if owner>0 then counts[owner]=counts[owner]+1 end end
  set(t,'godText','仙族 '..counts[1]..'城');set(t,'evilText','魔族 '..counts[2]..'城');set(t,'peopleText','人族 '..counts[3]..'城')
 elseif tournament(key)then
  local q=s.challengeBinding;local b=v.bracket
  local finished=v.ended or v.champion
  local championName=b and (b.champion~=nil and b.entrants[tostring(b.champion)].name or '无人夺冠') or (Offline.state.role.name or '我方')
  set(q,'lblStateDesc1',finished and ('本届冠军：'..championName) or (v.enrolled and R.target(key,v.stage or 1).name or '擂台赛报名 / 观战'))
  set(q,'lblLeftTime','随时开战 · 次数不限');set(q,'lblStateDesc2',s.key=='putian'and '普天同庆 · 报名冻结基础阵容，不计额外培养' or '三个阵容，三局两胜；赛程手动推进')
  set(q,'lblStateDesc3',finished and '可免费报名或观战新一届' or (b and b.spectator and (s.key=='putian'and '八强产生后可助威，支持冠军功勋100' or '八强产生后可助威，支持冠军获得功勋300') or '不报名也可进入赛场观战并助威'))
  if key=='putian'and v.putianRankReceipt then
   set(q,'lblStateDesc3','本届排名奖励：'..R.rewardText({v.putianRankReceipt.award})..'，已到账')
  end
  set(q,'lblGongXun',require('offline/FeatureEconomy').points(Offline.state,card_cs_pb.POINTS_GUILDFIGHT))
  visible(q.ApplyNode,true);visible(q.championNode,finished)
  local apply=not v.enrolled or finished or v.eliminated
  visible(q.btnApply,apply);visible(q.btnApplyRightNow,false);visible(q.btn_enter_arena,true)
  if q.btnApply then q.btnApply:setPosition(ccp(-135,-200))end
  if q.btn_enter_arena then q.btn_enter_arena:setPosition(ccp(apply and 135 or 0,-201))end
  set(q,'championName',championName)
  if q.site_node then
   q.site_node:removeAllChildrenWithCleanup(true)
   for i=1,32 do
    local sp=CCSprite:create('challenge/site_challenge.png');sp:setScale(.7)
    local col=(i-1)%8;local row=math.floor((i-1)/8)
    sp:setPosition(ccp(-196+col*56,80-row*48));q.site_node:addChild(sp)
   end
   text(q.site_node,v.enrolled and('当前：'..R.target(key,v.stage or 1).name)or '32位参赛者 · 免费报名',0,-130,20)
  end
 end
end
local function ensureTournamentTab(s,kind)
 local t=s.binding
 if kind=='rank' and not s.rankBinding then
  local rank={}
  rank.OnBtnScoreRankClicked=function()if not s.busy then s.rankTab='score';s.draw()end end
  rank.OnBtnPowerRankClicked=function()showPowerRank(s,2)end
  rank.OnRankAwardRuleBtnClicked=function()showRules(s)end;rank.onRankPowerRuleBtnClicked=rank.OnRankAwardRuleBtnClicked
  local rn,rt,rr=native('challenge_rank','ChallengeRankLayer',rank)
  rn:setContentSize(CCSizeMake(0,0));rn:setAnchorPoint(ccp(0,0))
  -- The enclosing challenge page already has the screen-center offset. The
  -- CCB subdocument's root group also carries a screen-relative position;
  -- remove that second offset while keeping all original child positions.
  local rankCenter=assert(rt.scoreLayer and rt.scoreLayer:getParent(),'擂台排行界面缺少内容节点')
  rankCenter:stopAllActions();rankCenter:setPosition(ccp(0,0))
  t.layerRank:addChild(rn);s.rankBinding=rt;s.restore[#s.restore+1]=rr

 elseif kind=='log' and not s.reportBinding then
  local report={}
  report.OnBtnAllClicked=function()s.reportTab='all';s.draw()end
  report.OnBtnMyClicked=function()s.reportTab='mine';s.draw()end
  local ln,lt,lr=native('challenge_report','ChallengeReportLayer',report)
  ln:setContentSize(CCSizeMake(0,0));ln:setAnchorPoint(ccp(0,0))
  local reportCenter=assert(lt.layerMyReport and lt.layerMyReport:getParent(),'擂台战报界面缺少内容节点')
  reportCenter:stopAllActions();reportCenter:setPosition(ccp(0,0))
  for _,page in ipairs({lt.layerMyReport,lt.layerArenaInfo})do
   page:setContentSize(CCSizeMake(0,0));page:setAnchorPoint(ccp(0,0));page:setPosition(ccp(0,0))
  end
  t.layerRecord:addChild(ln);s.reportBinding=lt;s.restore[#s.restore+1]=lr
 end
end
local pendingOpen
local function cancelPendingOpen()
 if pendingOpen then
  SchedulerCom:unscheduleScriptEntry(pendingOpen.entry)
  pendingOpen=nil
 end
end
function U.open(key)
 if Work.busy()or P.busy()then
  cancelPendingOpen()
  err('当前战斗或操作尚未结束，请稍后再试')
  return false
 end
 if #Offline.pending>0 then
  cancelPendingOpen()
  local request={key=key,scene=g_runscenename,attempts=0}
  pendingOpen=request
  request.entry=SchedulerCom:scheduleScriptFunc(function()
   if pendingOpen~=request then return end
   if g_runscenename~=request.scene then cancelPendingOpen();return end
   request.attempts=request.attempts+1
   if Work.busy()or P.busy()then
    cancelPendingOpen();err('当前战斗或操作尚未结束，请稍后再试')
   elseif #Offline.pending==0 then
    cancelPendingOpen();U.open(request.key)
   elseif request.attempts>=100 then
    cancelPendingOpen();err('消息处理时间过长，请稍后重试')
   end
  end,0.1,false)
  if not request.entry then pendingOpen=nil;err('无法打开活动，请稍后重试');return false end
  Offline.schedule()
  return true
 end
 cancelPendingOpen()
 local scene=g_runscenename
 local function initialized(ok,why,cancelled)
  if g_runscenename~=scene or cancelled then return end
  if ok then U.show(key)else err(why)end
 end
 if Offline.state.localWar and Offline.state.localWar.modes[key]then
  local saved=Offline.state.localWar.modes[key]
  if R.mode(key).guild and saved.guildLocked and not (U.session and U.session.key==key and U.session.fieldRoot)then
   return Work.start(Offline,{},function()W.leaveGuild(Offline,key)end,initialized)
  end
  return U.show(key)
 end
 return Work.start(Offline,{},function()W.profile(Offline,key)end,initialized)
end
function U.show(key,initialTab)
 if Work.busy()or P.busy()then return false end
 local ok,v=pcall(W.profile,Offline,key);if not ok then err(v);return false end
 if ReleaseRunningUIPage and ReleaseRunningUIPage()==false then return false end
 U.hide();local cfg=assert(config[key]);local s={key=key,live=true,restore={},page=1,selected=1,tab=1}
 U.session=s;U.lastMode=key;s.cellOwners={}
 local function switch(index)
  if s.busy then return end
  if tournament(key) and index==2 and s.rankTab=='power'then return showPowerRank(s,index)end
  s.tab=index;s.custom=nil;s.page=1;s.subButton=nil;s.draw()
 end
 local c={}
 local function bind(names,fn)for _,name in ipairs(names)do c[name]=fn end end
 bind({'onCityClicked','onBaseClicked','onMainClicked','onArenaClicked','onSkyBattleClicked','onGroundBattleClicked'},function()switch(1)end)
 bind({'onRankClicked'},function()switch(key=='camp'and 3 or 2)end)
 bind({'onBpClicked'},function()showPowerRank(s,2)end)
 bind({'onRecordClicked'},function()switch(3)end)
 bind({'onReportClicked'},function()switch(4)end)
 bind({'onGuildClicked'},function()switch(5)end)
 local sub={onTopRankClicked='btnTopRank',onSubRankClicked='btnSubRank',onKillRankClicked='btnKillRank',onDeadRankClicked='btnDeadRank',onScoreRankClicked='btnScoreRank',
  onGuildDailyClicked='btnGuildDaily',onGuildWeeklyClicked='btnGuildWeekly',onGuildPowerClicked='btnGuildPower',
  onGangfightReportClicked='btnGangfightReport',onGangfightEventClicked='btnGangfightEvent',onGangfightAllReportClicked='btnGangfightAllReport',onGangfightMyReportClicked='btnGangfightMyReport',
  onRecordReportClicked='btnRecordReport',onRecordEventClicked='btnRecordEvent',onAllReportClicked='btnAllReport',onMyReportClicked='btnMyReport'}
 for selector,buttonName in pairs(sub)do local n=buttonName;c[selector]=function()s.page=1;s.subButton=n;s.draw()end end
 c.onChangeArrayClicked=function()roster(s)end
 local node,t,restore=native(cfg.file,cfg.doc,c);s.layer=node;s.binding=t;U.layer=node;s.restore[#s.restore+1]=restore
 if tournament(key)then
  local q={onGuideClicked=function()showRules(s)end,onChangeArrayClicked=function()roster(s)end,
   onApplyClicked=function()enroll(s,1,true)end,onApplyRightNowClicked=function()enroll(s,1,true)end,
   onEnterArenaClicked=function()
    local v=W.profile(Offline,s.key)
    invoke(s,function()if not v.enrolled or v.ended then return W.spectateChallenge(Offline,s.key)else return W.ensureChallenge(Offline,s.key)end end,function()s.custom='bracket'end)
   end}
  local sub,qt,qr=native('challenge_main','ChallengeMainLayer',q)
  -- This subdocument is positioned in screen percentages in the original.
  -- The parent is already centered: use the native content origin once.
  sub:setPosition(ccp(0,0));if qt.layerArena then qt.layerArena:setPosition(ccp(0,0))end
  t.layerArena:addChild(sub);s.challengeBinding=qt;s.restore[#s.restore+1]=qr

 end
 on(t,'btnGuide',function()showRules(s)end)
 -- Buttons with CCB callbacks are already bound; only empty selectors need handlers.
 if key=='guild'or key=='worldguild'then
  on(t,'btnChangeArray',function()roster(s)end)
  on(t,'btnEnterBattle',function()invoke(s,function()return W.enterGuild(Offline,s.key,s.selected)end,function()s.custom='guildfield'end)end)
  for id=2,9 do local cityID=id;on(t,'btnCity'..id,function()city(s,cityID)end)end
 elseif key=='camp'then
  on(t,'btnSignUp',function()chooseSide(s)end)
  on(t,'btnEnterBattle',function()attack(s,s.selected)end)
  on(t,'lblRuneOpenBox',function()openBoxes(s)end)
 elseif key=='world'then
  on(t,'btnSignUp',function()worldSignup(s)end)
  on(t,'btnEnterBattle',function()
   if not W.profile(Offline,key).enrolled then worldSignup(s)
   else s.custom='map';s.draw()end
  end)
 end
 local overlay
 s.draw=function(profile)
  if not s.live then return end
  local p=profile or W.profile(Offline,key)
  if s.custom=='guildfield'and s.fieldRoot and s.guildPresentation then
   if require('offline/GuildFieldPresentation').refresh(s,p)then return end
  end
  if s.custom=='map'and s.mapView then updateWorldMap(s,p);return end
  cancelBuild(s)
  require('offline/GuildFieldPresentation').close(s)
  if tournament(s.key) and not s.custom and downToolBar and NavbarLayer then downToolBar:HideDownToolBar();NavbarLayer.showNavbar() end
  if s.fieldRoot then s.fieldRoot:removeFromParentAndCleanup(true);s.fieldRoot=nil;s.battleUI=nil end
  if s.fieldRestore then for i=#s.fieldRestore,1,-1 do s.fieldRestore[i]()end;s.fieldRestore=nil end
  if s.mapHud then s.mapHud:removeFromParentAndCleanup(true);s.mapHud=nil end
  if s.mapHudRestore then s.mapHudRestore();s.mapHudRestore=nil end
  if overlay then overlay:removeFromParentAndCleanup(true)end
  clearCells(s)
  s.scroll=nil;s.mapView=nil
  local selected=cfg.tabs[s.tab]
  if tournament(key)then ensureTournamentTab(s,selected[1])end
  visible(t.nodePage,false);visible(t.spRecordRedDot,false);visible(t.spReportRedDot,false)
  for i,item in ipairs(cfg.tabs)do visible(t[item[3]],i==s.tab);if t[item[2]]then t[item[2]]:setEnabled(i~=s.tab)end end
  local parent=assert(t[selected[3]],'原版界面容器缺失：'..selected[3])
  if tournament(key)and selected[1]=='rank'then
   local q=s.rankBinding;local power=s.rankTab=='power'
   visible(q.scoreLayer,not power);visible(q.powerLayer,power);visible(q.scoreDesc,not power);visible(q.powerDesc,power)
   if q.btnScoreRank then q.btnScoreRank:setEnabled(power)end;if q.btnPowerRank then q.btnPowerRank:setEnabled(not power)end
   set(q,'score',p.score);set(q,'scorePower',p.score);set(q,'rank','本机战局');set(q,'lblPowerRankNum','本机战局')
   parent=power and q.powerLayer or q.scoreLayer
  elseif tournament(key)and selected[1]=='log'then
   local q=s.reportBinding;local mine=s.reportTab=='mine'
   visible(q.layerMyReport,mine);visible(q.layerArenaInfo,not mine)
   if q.btnAllReport then q.btnAllReport:setEnabled(mine)end;if q.btnMyReport then q.btnMyReport:setEnabled(not mine)end
   parent=mine and q.layerMyReport or q.layerArenaInfo
  end
  overlay=CCNode:create();parent:addChild(overlay,10)
  if s.custom then
   -- Hide the original page's controls only while the local selection panel is open.
   visible(parent,false)
   overlay:removeFromParentAndCleanup(true);overlay=CCNode:create()
   node:addChild(overlay,20)
   overlay:setPosition(ccp(g_WinSize.width/2,g_WinSize.height*.43))
   if s.custom=='team'then drawRoster(s,overlay,p)
   elseif s.custom=='map'then worldMap(s,overlay,p)
   elseif s.custom=='bracket'then bracket(s,p)
   elseif s.custom=='guildfield'then
    local opened,reason=pcall(guildField,s,p)
    if not opened then
     s.custom=nil;s.draw(p);err(reason)
     invoke(s,function()return W.leaveGuild(Offline,s.key)end)
    end
   end
  elseif selected[1]=='field'then drawField(s,overlay,p)
  else drawList(s,overlay,p,selected[1])end
 end
 if initialTab=='log'then for i,item in ipairs(cfg.tabs)do if item[1]=='log'then s.tab=i;break end end
 elseif initialTab=='bracket'and tournament(key)then s.custom='bracket' end
 node:registerScriptHandler(function(event)
  if event=='cleanup'then
   cancelBuild(s)
   require('offline/GuildFieldPresentation').close(s)
   s.live=false;if s.busy then Work.cancel()end
   if U.session==s then U.session=nil;U.layer=nil end
   if s.fieldRestore then for i=#s.fieldRestore,1,-1 do s.fieldRestore[i]()end;s.fieldRestore=nil end
   if s.mapHudRestore then s.mapHudRestore();s.mapHudRestore=nil end
   if s.modalRestore then s.modalRestore();s.modalRestore=nil end
   for _,name in ipairs(s.cellOwners or{})do ccb[name]=nil end
   for i=#s.restore,1,-1 do s.restore[i]()end
  end
 end)
 GetMainScene():addChild(node,g_order_other or 10,g_tagLocalWarLayer)
 g_runscenename=g_tagLocalWarLayer;g_prescenename=g_tagGangfightEntranceLayer
 if showBackground then showBackground()end;if RoleinfoLayer then RoleinfoLayer.showRoleinfo()end;if NavbarLayer then NavbarLayer.showNavbar()end
 s.draw(v);return true
end
function U.result(record)
 if record.seriesIndex then
  messagebox:create1(R.mode(record.mode).name..'战报 · 第'..record.seriesIndex..'局',record.won and ((record.playerName or '我方')..'获胜') or (record.battle.challengeTie and '伤害相同，双方淘汰' or (record.name..'获胜')),nil,nil,function()FightVedio.watchOver()end);return
 end
 messagebox:create1(R.mode(record.mode).name,R.target(record.mode,record.target).name..(record.won and ' · 获胜'or ' · 失利')..'\n'..R.rewardText(record.awards),nil,nil,function()FightVedio.watchOver()end)
end
return U
