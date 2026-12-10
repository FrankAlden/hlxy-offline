local U={}
local Raid=require('offline/RealmRaid')
local Mail=require('offline/JourneyMail')
local Work=require('offline/TrustWork')
local Queue=require('offline/ArenaEntryQueue')
local Replay=require('offline/LocalArenaUI')

local title='三界讨伐'
local tag=52121
local width,height=560,750
local ink={29,25,48}
local panel={58,43,80}
local selected={77,58,111}
local gold={251,220,151}
local white={248,241,253}
local muted={208,194,227}
local layer,job,draw,sequence
local party=1

local function label(parent,value,x,y,size,color,lineWidth,lineHeight)
 local node=CCLabelTTF:create(value,'Arial',size)
 if lineWidth then
  node:setDimensions(CCSizeMake(lineWidth,lineHeight or 36))
  node:setHorizontalAlignment(kCCTextAlignmentCenter)
 end
 node:setColor(ccc3(color[1],color[2],color[3]))
 node:setPosition(ccp(x,y))
 parent:addChild(node)
end

local function rect(parent,x,y,w,h,color,alpha)
 local node=CCLayerColor:create(ccc4(color[1],color[2],color[3],alpha or 255))
 node:setContentSize(CCSizeMake(w,h))
 node:setPosition(ccp(x,y))
 parent:addChild(node)
 return node
end

local function button(parent,value,x,y,w,callback,enabled)
 local text=CCLabelTTF:create(value,'Arial',20)
 local bg=CCScale9Sprite:create('image/config/system/btn_guest_login.png')
 local node=CCControlButton:create(text,bg)
 node:setPosition(ccp(x,y))
 node:setPreferredSize(CCSizeMake(w,42))
 node:setTouchPriority(-201)
 node:setEnabled(enabled~=false)
 node:addHandleOfControlEvent(callback,CCControlEventTouchUpInside)
 parent:addChild(node)
end

function U.addEntry(cell)
 local entry=rect(cell,10,8,560,128,panel)
 rect(entry,0,0,560,3,gold)
 label(entry,title,280,82,38,white)
 label(entry,'协力讨伐首领 · 三队依次接战',280,37,21,gold)
end

local function notice(why)
 local text=(tostring(why):match('^[^\n]+')or tostring(why)):gsub('^.-%.lua:%d+:%s*','')
 messagebox:create1(title,text)
end

local function play(record)
 local owner=layer
 Replay.play(record,function()return owner and layer==owner end)
end

local function fight(view)
 if job or Replay.busy()or Work.busy()then return end
 local owner=layer
 local pending={owner=owner}
 local count=party
 job=pending
 local previous=Offline.state.realmRaid
 local mailCount=previous and #previous.mail or 0
 local function fail()
  if job~=pending then return end
  job=nil
  if layer==owner then draw();notice('当前操作正在处理，请稍后再试')end
 end
 local function launch()
  if layer~=owner or job~=pending then return end
  local result
  pending.running=Work.start(Offline,{},function()result=Raid.fight(Offline,view.day,view.serial,count)end,
   function(ok,why,cancelled)
    if job==pending then job=nil end
    if ok and #Offline.state.realmRaid.mail>mailCount then Mail.list(Offline);Offline.schedule()end
    if cancelled or layer~=owner then return end
    draw()
    if not ok then notice(why);return end
    sequence=result.records
    play(sequence[1])
   end)
  if not pending.running then fail()end
 end
 if Offline.scheduled or #Offline.pending>0 then
  if Queue.wait('realm-raid-fight',g_runscenename,launch,fail)then Offline.schedule()
  else fail()end
 else launch()end
 if job==pending then draw()end
end

local function close()
 sequence=nil
 if not layer then return end
 Replay.cancelPreparation()
 layer:removeFromParentAndCleanup(true)
end

local function mainTeam()
 local members={}
 for _,member in ipairs(Offline.state.team)do
  local card=Offline.find(member.instID)
  local hero=card and card_hero_desc[card.resID]
  if hero then members[#members+1]=hero.Name end
 end
 if #members==0 then return '请先设置出战队伍' end
 return table.concat(members,' · ')
end

local function result(parent,record)
 local caption='第'..record.stage..'阶'..(record.won and '通关' or '未通关')
 label(parent,'最近战绩  '..caption..'  ·  共 '..record.rounds..' 回合',280,219,22,gold)
 if record.award then label(parent,record.award..'已发至系统邮件',280,186,17,muted)end
 for i,wave in ipairs(record.records)do
  local row=wave
  button(parent,'第'..i..'队战报',98+(i-1)*182,133,155,function()sequence=nil;play(row)end,not job)
 end
end

draw=function()
 if not layer then return end
 layer:removeAllChildrenWithCleanup(true)
 local win=CCDirector:sharedDirector():getWinSize()
 local scale=math.min(win.width/600,win.height/810)
 local parent=rect(layer,(win.width-width*scale)/2,(win.height-height*scale)/2,width,height,ink)
 parent:setScale(scale)
 local view=Raid.view(Offline)
 local bosses=view.boss
 local names=card_hero_desc[bosses.guards[1]].Name..'、'..card_hero_desc[bosses.guards[2]].Name
 label(parent,title,280,698,37,gold)
 rect(parent,18,501,524,151,panel)
 label(parent,'第 '..view.stage..' / 10 阶',280,628,23,muted)
 label(parent,card_hero_desc[bosses.id].Name..' · '..bosses.trait,280,587,28,white)
 label(parent,'护卫  '..names,280,545,20,muted)
 label(parent,'我的出战阵容',280,475,21,gold)
 label(parent,mainTeam(),280,441,19,white,512,39)
 for i=1,#Raid.bonus do
  local count=i
  local x=98+(i-1)*182
  if party==i then rect(parent,x-80,360,160,48,selected)end
  button(parent,i..' 队接战',x,385,146,function()party=count;draw()end,not job)
 end
 local bonus=Raid.bonus[party]
 local assist=party==1 and '仅自己的队伍出战' or
  (party-1)..' 队本地助战 · 生命、攻击、双防 +'..bonus..'%'
 label(parent,assist,280,340,19,muted)
 local best='今日最高 '..view.stageToday..' 阶'
 if view.rounds>0 then best=best..' · '..view.rounds..' 回合'end
 label(parent,best..'   历史最高 '..view.highest..' 阶',280,295,22,white)
 if view.latest then result(parent,view.latest)
 else label(parent,'每队最多 30 回合，敌方战况继承。',280,190,20,muted)end
 local caption=view.stageToday==10 and '重打第 10 阶' or
  (view.latest and view.latest.day==view.day and not view.latest.won and '重新挑战' or
   (view.stageToday>0 and '继续挑战' or '确认阵容并挑战'))
 if job then caption='正在结算…'end
 button(parent,'返回活动',105,60,151,close)
 button(parent,caption,387,60,236,function()fight(view)end,not job and view.canFight)
end

function U.result(record)
 local nextWave=sequence and sequence[record.number]==record and sequence[record.number+1]
 local caption=record.won and '讨伐胜利' or (nextWave and '下一队接战' or '战斗结束')
 messagebox:create1(title,'第'..record.number..'队 · '..caption,
  nil,nil,function()FightVedio.watchOver()end)
end

function U.open()
 if layer then return true end
 local scene=GetMainScene()
 if not scene then return false end
 local previous=Raid.view(Offline).latest
 party=previous and previous.party or 1
 local refreshed,why=pcall(Raid.refresh,Offline)
 if not refreshed then notice(why);return false end
 if why then Mail.list(Offline);Offline.schedule()end
 local owner=CCLayerColor:create(ccc4(12,8,23,245))
 layer=owner
 owner:registerScriptTouchHandler(function()return true end,false,-200,true)
 owner:setTouchEnabled(true)
 owner:registerScriptHandler(function(event)
  if event~='cleanup' or layer~=owner then return end
  if job and job.owner==owner then
   if job.running then Work.cancel()else Queue.cancel('realm-raid-fight')end
   job=nil
  end
  layer=nil
 end)
 scene:addChild(owner,(g_order_secondlayer or 200)+2,tag)
 draw()
 return true
end

function U.back(record)
 local queue=sequence
 local nextWave=record and queue and queue[record.number]==record and queue[record.number+1]
 close()
 PWorldLayer.CreatePworldFFFF({TabType=PworldType.Active,pworldtype=PworldType.Active,contentType='activity1'})
 if U.open() and nextWave then
  sequence=queue
  play(nextWave)
 end
end

return U
