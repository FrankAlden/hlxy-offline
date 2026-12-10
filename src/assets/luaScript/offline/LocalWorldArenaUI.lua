local U={};local W=require('offline/LocalWorldArena');local A=require('offline/LocalArena')
local P=require('offline/LocalArenaUI');local T=require('offline/Tasks')
local function label(p,t,x,y,size)local n=CCLabelTTF:create(t,'Arial',size or 21);n:setPosition(ccp(x,y));p:addChild(n);return n end
local function button(p,t,x,y,fn,width)
 local n=CCControlButton:create(CCLabelTTF:create(t,'Arial',20),CCScale9Sprite:create('image/config/system/btn_guest_login.png'))
 n:setPreferredSize(CCSizeMake(width or 180,44));n:setPosition(ccp(x,y));n:setTouchPriority(g_Priority_ThirdLayer_Button_Default or -140)
 n:addHandleOfControlEvent(fn,CCControlEventTouchUpInside);p:addChild(n);return n
end
function U.hide()
 local layer=GetMainScene():getChildByTag(g_tagWorldPVPLayer);if layer then layer:removeFromParentAndCleanup(true)end
end
function U.roundRecord(series,i)
 local r=T.clone(series.rounds[i]);r.returnMode='world';r.ratingBefore=series.ratingBefore;r.rating=series.rating
 r.reward=series.reward;r.score=series.score;return r
end
function U.roundResult(r)
 messagebox:create1(r.won and '本局胜利' or '本局失利',
  r.name..'\n系列赛比分 '..r.score..'\n系列赛积分 '..r.ratingBefore..' → '..r.rating..'\n系列赛金币 +'..r.reward..'（已一次结算）',
  nil,nil,function()FightVedio.watchOver()end)
end
function U.show(mode)
 ReleaseRunningUIPage();U.hide()
 local layer=CCLayer:create();layer:setPosition(ccp(g_WinSize.width/2-310,110))
 local body=CCNode:create();layer:addChild(body)
 local live,busy=true,false;local tab=mode or 'main';local page=1;local draft;local editTeam=1;local choosing=false
 local status=label(layer,'本地唯吾独尊',310,615,25);local draw
 local function invoke(fn)
  if busy or not live or P.busy()then return end;busy=true
  local ok,err=xpcall(fn,debug.traceback);busy=false
  if not ok then messagebox:create1('本地唯吾独尊',tostring(err):match('^[^\n]+'))end
  if live then draw()end
 end
 local function name(id)
  local c=Offline.find(id);return c and card_hero_desc[c.resID].Name or '失效卡牌'
 end
 draw=function()
  body:removeAllChildrenWithCleanup(true)
  local a=W.profile(Offline);status:setString('唯吾独尊 · '..A.tier(a.rating)..' · '..a.rating..'分')
  button(body,'五队挑战',115,550,function()tab='main';draft=nil;draw()end)
  button(body,'排行榜',310,550,function()tab='rank';page=1;draw()end)
  button(body,'战绩',505,550,function()tab='log';page=1;draw()end)
  if tab=='edit'then
   local team=draft[editTeam]
   label(body,'编辑第'..editTeam..'队 · 同一张卡不能重复上阵',310,492,21)
   if choosing then
    local pool={};local used={};for _,t in ipairs(draft)do for _,m in ipairs(t.members)do used[m.instID]=true end end
    for _,c in ipairs(Offline.state.cards)do local h=card_hero_desc[c.resID]
     if h and(h.Type==1 or h.Type==2)and not used[c.instID]then pool[#pool+1]=c end
    end
    table.sort(pool,function(x,y)return x.instID<y.instID end)
    for i=(page-1)*6+1,math.min(#pool,page*6)do local c=pool[i]
     button(body,name(c.instID)..' Lv'..c.level,310,440-((i-1)%6)*48,function()
      team.members[#team.members+1]={instID=c.instID,arrayPos=#team.members+1};team.leader=team.leader or c.instID
      choosing=false;draw()
     end,420)
    end
    button(body,'上一页',120,125,function()page=math.max(1,page-1);draw()end,150)
    button(body,'取消选卡',310,125,function()choosing=false;draw()end,170)
    button(body,'下一页',500,125,function()page=math.min(math.max(1,math.ceil(#pool/6)),page+1);draw()end,150)
   else
    for i,m in ipairs(team.members)do
     button(body,(m.instID==team.leader and '队长 'or '队员 ')..name(m.instID)..'（点击移除）',310,440-(i-1)*48,function()
      table.remove(team.members,i)
      for j,v in ipairs(team.members)do v.arrayPos=j end
      if m.instID==team.leader then team.leader=team.members[1]and team.members[1].instID or 0 end
      draw()
     end,480)
    end
    if #team.members<5 then button(body,'添加角色',310,180,function()choosing=true;page=1;draw()end,250)end
    button(body,'轮换队长',120,125,function()
     for i,m in ipairs(team.members)do if m.instID==team.leader then team.leader=team.members[i%#team.members+1].instID;break end end;draw()
    end,160)
    button(body,'前一队',310,125,function()editTeam=math.max(1,editTeam-1);draw()end,150)
    button(body,'后一队',500,125,function()editTeam=math.min(5,editTeam+1);draw()end,150)
   end
   button(body,'保存进攻阵容',310,60,function()invoke(function()W.setTeams(Offline,draft);draft=nil;tab='main'end)end,250)
  elseif tab=='rank'then
   local list=W.rank(Offline)
   for i=(page-1)*7+1,math.min(#list,page*7)do local r=list[i]
    label(body,i..'. '..r.name..(r.bot and ''or ' [我]')..' '..r.rating..'分',310,480-((i-1)%7)*47,20)
   end
   button(body,'上一页',170,105,function()page=math.max(1,page-1);draw()end)
   button(body,'下一页',450,105,function()page=math.min(math.ceil(#list/7),page+1);draw()end)
  elseif tab=='log'then
   for i=(page-1)*5+1,math.min(#a.reports,page*5)do local r=a.reports[i]
    label(body,(r.won and '胜 'or '负 ')..r.score..' '..r.name..' '..r.ratingBefore..'→'..r.rating,310,480-((i-1)%5)*48,20)
   end
   if #a.reports==0 then label(body,'还没有完成的五队挑战',310,420)end
   button(body,'上一页',170,205,function()page=math.max(1,page-1);draw()end)
   button(body,'下一页',450,205,function()page=math.min(math.max(1,math.ceil(#a.reports/5)),page+1);draw()end)
   if a.last then
    label(body,'最近一场：逐局播放，不重复发奖',310,150,20)
    for i,r in ipairs(a.last.rounds)do button(body,'第'..i..'局'..(r.won and '胜'or '负'),65+(i-1)*122,90,function()
     P.play(U.roundRecord(a.last,i),function()return live end,status)
    end,115)end
   end
  else
   label(body,a.attackSaved and '进攻阵容已保存 · 重启保留 · 先赢三局获胜'or '五队依次对战，先赢三局获胜，无助战',310,488,20)
   for i=1,5 do local team=a.teams[i];local names={}
    if team then for _,m in ipairs(team.members)do names[#names+1]=(m.instID==team.leader and '★'or '')..name(m.instID)end end
    label(body,'第'..i..'队：'..(#names>0 and table.concat(names,' / ')or '尚未设置'),310,447-(i-1)*35,17)
   end
   button(body,'推荐最强五队',165,245,function()invoke(function()W.autoTeams(Offline)end)end,240)
   button(body,'编辑五队',455,245,function()
    if #a.teams~=5 then messagebox:create1('提示','请先自动分配五队');return end
    draft=T.clone(a.teams);editTeam=1;choosing=false;tab='edit';draw()
   end,240)
   label(body,a.pending and(a.pending.name..' '..a.pending.rating..'分')or '先设置五队，再匹配人机',310,192,21)
   button(body,a.pending and '更换五队对手'or '匹配五队人机',165,140,function()invoke(function()W.match(Offline)end)end,240)
   if a.pending then button(body,'开始五队挑战',455,140,function()invoke(function()
    local series=W.challenge(Offline,a.pending.ticket);tab='log'
    P.play(U.roundRecord(series,1),function()return live end,status)
   end)end,240)end
   label(body,'胜金币+30000，负+5000；不扣体力',310,80,20)
  end
 end
 layer:registerScriptHandler(function(event)if event=='cleanup'then live=false;P.cancelPreparation()end end)
 GetMainScene():addChild(layer,g_order_other,g_tagWorldPVPLayer)
 showBackground();RoleinfoLayer.showRoleinfo();NavbarLayer.showNavbar();g_runscenename=g_tagWorldPVPLayer
 draw();return layer
end
return U
