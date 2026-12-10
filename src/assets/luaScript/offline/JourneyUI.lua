local U={}
local J=require('offline/Journey')
local Treasures=require('offline/JourneyTreasures')
local Items=require('offline/JourneyItems')
local Events=require('offline/JourneyEvents')
local Relics=require('offline/JourneyRelics')
local Work=require('offline/TrustWork')
local Queue=require('offline/ArenaEntryQueue')
local Arena=require('offline/LocalArenaUI')

local tag=52111
local title='重走西天路'
local width=640
local ink={22,34,55}
local panel={35,53,78}
local selected={56,83,111}
local gold={248,218,145}
local white={239,244,248}
local muted={178,195,212}
local sage={159,213,179}
local rose={248,170,157}
local routeNames={battle='普通战',elite='精英战',boss='妖王战',camp='营地',chest='宝箱',shop='商人',event='奇遇'}
local ending={victory='四难通关',defeat='队伍战败',abandoned='已放弃旅程'}
local lootTitles={trump='选择专属法宝',fofa='选择佛法十四重',rune='分配局内符文'}
local relicTitles={start='出发仙宝',elite='精英战仙宝',boss='妖王仙宝'}
local pages={{'route','行程'},{'team','队伍'},{'bag','背包'},{'relics','仙宝'}}
local layer,layout
local viewState
local draw
local fightJob

local function redraw(page)
 viewState={page=page or 'route',picks={}}
 draw()
end

local function close()
 if layer then layer:removeFromParentAndCleanup(true);layer=nil;layout=nil end
end

local function rect(x,y,w,h,color,alpha)
 local node=CCLayerColor:create(ccc4(color[1],color[2],color[3],alpha or 255))
 node:setContentSize(CCSizeMake(w,h))
 node:setPosition(ccp(x,layout.height-y-h))
 layout.node:addChild(node)
end

local function text(value,x,y,size,color,options)
 local node=CCLabelTTF:create(value,'Arial',size)
 if options and options.width and node.setDimensions then
  node:setDimensions(CCSizeMake(options.width,options.height or size*2))
  if node.setHorizontalAlignment then
   node:setHorizontalAlignment(options.left and kCCTextAlignmentLeft or kCCTextAlignmentCenter)
  end
 end
 if options and options.left then node:setAnchorPoint(ccp(0,.5)) end
 node:setPosition(ccp(x,layout.height-y))
 local c=color or white;node:setColor(ccc3(c[1],c[2],c[3]))
 layout.node:addChild(node)
end

local function button(value,x,y,w,fn,enabled,h)
 local caption=CCLabelTTF:create(value,'Arial',20)
 local bg=CCScale9Sprite:create('image/config/system/btn_guest_login.png')
 local node=CCControlButton:create(caption,bg)
 node:setPreferredSize(CCSizeMake(w,h or 46))
 node:setPosition(ccp(x,layout.height-y))
 node:setTouchPriority(-201)
 node:setEnabled(enabled~=false)
 if fn then node:addHandleOfControlEvent(fn,CCControlEventTouchUpInside) end
 layout.node:addChild(node)
end

local function notice(reason)
 local line=tostring(reason):match('^[^\n]+') or tostring(reason)
 messagebox:create1(title,line:gsub('^.-%.lua:%d+:%s*',''))
end

local function action(fn,rev,value,keepPage)
 if fightJob or Arena.busy() or Work.busy() then return end
 local previous=Offline.state.journey
 local previousMail=previous and #previous.mail or 0
 local owner=layer
 local function finished(ok,result)
  if ok and #Offline.state.journey.mail>previousMail then
   require('offline/JourneyMail').list(Offline);Offline.schedule()
  end
  if not owner or layer~=owner then return end
  if not ok then notice(result);return end
  if type(result)=='table' and result.battle then
   Arena.play(result,function()return layer==owner end)
  else
   redraw(keepPage and viewState.page or 'route')
  end
 end
 if fn==J.fight then
  local job={owner=owner}
  fightJob=job
  local function failed()
   if fightJob~=job then return end
   fightJob=nil
   if layer==owner then draw();notice('当前操作正在处理，请稍后再试')end
  end
  local function launch()
   if layer~=owner or fightJob~=job then return end
   local result
   job.running=Work.start(Offline,{},function()result=fn(Offline,rev,value)end,function(ok,why,cancelled)
    if fightJob==job then fightJob=nil end
    if not cancelled then finished(ok,ok and result or why)end
   end)
   if not job.running then failed()end
  end
  if Offline.scheduled or #Offline.pending>0 then
   if Queue.wait('journey-fight',g_runscenename,launch,failed)then Offline.schedule()
   else failed()end
  else launch()end
  if fightJob==job then draw()end
  return
 end
 finished(pcall(fn,Offline,rev,value))
end

local function prompt(caption,fn)
 messagebox:create4(title,caption,fn)
end

local function heading(name,label)
 text(name,32,205,29,gold,{left=true})
 if label then text(label,32,244,20,muted,{left=true}) end
end

local function option(index,name,description,warning,fn)
 local y=277+(index-1)*81
 rect(32,y,576,72,viewState.option==index and selected or panel)
 text(name,47,y+19,21,white,{left=true})
 if description then
  text(description,47,y+45,17,muted,{left=true,width=432,height=29})
 end
 if warning then text(warning,47,y+63,16,rose,{left=true}) end
 if fn then
  button(viewState.option==index and '已选' or '选择',551,y+35,83,fn,true,36)
 end
end

local function switchOption(index)
 viewState.option=index
 draw()
end

local function toolbar(run,active,rev)
 if active then
  local y=layout.height-122
  rect(32,y-28,576,56,panel)
  for i,page in ipairs(pages)do
   local label=page[2]
   if page[1]=='bag' then label=label..' '..#(run.bag or {}) end
   if page[1]=='relics' then label=label..' '..#(run.relics or {}) end
   local key=page[1]
   button(label,104+(i-1)*144,y,132,function()redraw(key)end,viewState.page~=key,38)
  end
 end
 local y=layout.height-48
 button('回竞技',99,y,130,function()
  close()
  GangfightEntranceUI.showUI()
 end)
 if run and run.phase~='end' and not (run.rewardFlow and run.rewardFlow.final) then
  button('放弃本局',544,y,130,function()
   prompt('放弃本局？今日已消耗的次数会保留。',function()action(J.abandon,rev)end)
  end)
 end
end

local function progress(run)
 for i,name in ipairs(J.names)do
  local x=32+(i-1)*145
  rect(x,125,140,49,run.realm==i and selected or panel)
  text(name,x+70,147,20,run.realm>=i and gold or muted)
  if run.realm>=i then rect(x,170,140,4,run.realm==i and gold or sage) end
 end
end

local function lobby(view,run)
 if run then
  text(ending[run.ending] or '旅程结束',width/2,269,38,gold)
  text('胜场 '..run.wins,width/2,328,25)
  if run.rewarded then text('本周首通奖励已发至系统邮件',width/2,378,22,sage) end
 else
  text('三张白卡，四难取经',width/2,269,38,gold)
  text('选择仙宝，调整队伍，沿途收集道具。',width/2,332,23,muted)
  text('每周首通奖励于周一 0 点重置。',width/2,378,21,muted)
 end
 if view.used<J.daily then
  button('开始旅程',width/2,482,226,function()action(J.start,view.serial)end)
 else
  text('今日开局次数已用完',width/2,482,25,rose)
 end
end

local function draft(run,rev)
 local count=0
 for _ in pairs(viewState.picks)do count=count+1 end
 heading('挑选出发阵容','从六张白卡中选三张')
 for i,index in ipairs(run.pool)do
  local x=i%2==1 and 172 or 468
  local y=310+math.floor((i-1)/2)*71
  local checked=viewState.picks[index]
  button((checked and '已选 · ' or '')..J.draftName(index),x,y,254,function()
   viewState.picks[index]=not checked and true or nil
   draw()
  end,checked or count<3)
 end
 button('确认阵容  '..count..'/3',width/2,552,212,function()
  local picks={}
  for _,index in ipairs(run.pool)do if viewState.picks[index] then picks[#picks+1]=index end end
  action(J.pick,rev,picks)
 end,count==3)
end

local function rowsOfCards(run,y,fn,filter)
 for i,card in ipairs(run.cards)do
  local x=i%2==1 and 171 or 469
  local top=y+math.floor((i-1)/2)*76
  local hero=card_hero_desc[card.resID]
  local label=hero.Name..(card.hp==0 and ' · 阵亡' or ' · '..math.ceil(card.hp/10)..'%')
  local allowed=not filter or filter(card)
  if fn then
   button(label,x,top+23,263,function()fn(i,card)end,allowed,44)
  else
   rect(x-131,top,262,56,panel)
   text(hero.Name,x,top+17,22,card.hp==0 and muted or white)
   local flags=(card.trump and ' 宝' or '')..(card.fofa and ' 佛' or '')..(card.rune and ' 符' or '')
   text('站位 '..card.slot..'  ·  '..(card.hp==0 and '阵亡' or math.ceil(card.hp/10)..'%')..flags,x,top+40,17,muted)
   if card.hp>0 then rect(x-130,top+54,math.floor(260*card.hp/1000),2,sage) end
  end
 end
end

local function team(run,rev)
 heading('旅程队伍',J.canPlan(run) and '选择卡牌后可调整前后排。' or '这一阶段可查看队伍。')
 if viewState.card then
  local card=run.cards[viewState.card]
  text(card_hero_desc[card.resID].Name,320,295,25,gold)
  local apt=card.apt or {3,3,3}
  text('体魄 '..apt[1]..'  ·  锋芒 '..apt[2]..'  ·  根骨 '..apt[3],320,339,21,muted)
  text('前排',69,419,20,muted);text('后排',69,493,20,muted)
  for slot=1,6 do
   local pos=slot
   local y=slot<=3 and 419 or 493
   local x=190+((slot-1)%3)*149
   button(slot==card.slot and '当前位置' or '站位 '..slot,x,y,130,function()
    action(J.lineup,rev,{index=viewState.card,slot=pos},true)
   end,slot~=card.slot)
  end
  button('返回队伍',320,567,172,function()redraw('team')end)
 else
  rowsOfCards(run,287)
  if J.canPlan(run) then
   local y=291+math.ceil(#run.cards/2)*76
   for i,card in ipairs(run.cards)do
    local index=i
    local x=86+((i-1)%4)*155
    button('调整 '..card.slot..' 号位',x,y+math.floor((i-1)/4)*53,141,
     function()viewState.card=index;draw()end)
   end
  end
 end
end

local function bag(run,rev)
 local inventory=run.bag or {}
 heading('旅程背包',#inventory..' / '..Items.limit(run)..' 格'..
  (run.phase=='shop' and '  ·  可在商人处出售' or ''))
 if #inventory==0 then text('背包为空，可从战斗奖励和宝箱获得道具。',320,334,22,muted);return end
 local index=math.min(viewState.bagIndex or 1,#inventory)
 local item=Items.items[inventory[index]]
 rect(32,274,576,100,panel)
 text(item.name,54,304,26,gold,{left=true})
 text(item.text,54,342,20,white,{left=true})
 text(index..' / '..#inventory,558,304,19,muted)
 if viewState.use then
  if item.wash and viewState.card then
   for i,label in ipairs({'体魄','锋芒','根骨'})do
    local stat=i
    button(label,133+(i-1)*187,444,158,function()
     action(J.item,rev,{index=index,target=viewState.card,stat=stat},true)
    end)
   end
  else
   rowsOfCards(run,398,function(i)
    if item.wash then viewState.card=i;draw()
    else action(J.item,rev,{index=index,target=i},true) end
   end,function(card)return not Items.targetError(card,item)end)
  end
  button('取消',320,layout.height-213,154,function()viewState.use=nil;viewState.card=nil;draw()end)
 else
  button('上一件',111,423,139,function()viewState.bagIndex=index-1;draw()end,index>1)
  button('下一件',529,423,139,function()viewState.bagIndex=index+1;draw()end,index<#inventory)
  button('使用道具',320,423,161,function()
   if item.teamHeal then action(J.item,rev,{index=index},true)
   else viewState.use=true;draw() end
  end,J.canPlan(run))
  if run.phase=='shop' then
   button('出售 · '..item.sell..' 金币',320,499,198,function()
    action(J.item,rev,{index=index,sell=true},true)
   end)
  end
 end
end

local function heldRelics(run)
 local held=run.relics or {}
 heading('持有仙宝',#held..' 件  ·  仅本局旅程生效')
 if #held==0 then
  text('出发、击败精英或妖王时有机会获得仙宝。',320,332,23,muted)
  return
 end
 local start=(viewState.relicPage or 0)*4
 for i=start+1,math.min(start+4,#held)do
  local entry=Relics.catalog[held[i]]
  option(i-start,entry.name,entry.benefit,entry.cost)
 end
 if #held>4 then
  local y=layout.height-202
  button('上一页',142,y,140,function()viewState.relicPage=start/4-1;draw()end,start>0)
  button('下一页',498,y,140,function()viewState.relicPage=start/4+1;draw()end,start+4<#held)
 end
end

local function relicOffer(run,rev)
 heading(relicTitles[run.relicSource] or '选择仙宝','查看效果和代价，选一件带走。')
 for i,key in ipairs(run.relicOffer)do
  local choice=i
  local item=Relics.catalog[key]
  option(i,item.name,item.benefit,'代价 · '..item.cost,function()switchOption(choice)end)
 end
 local key=run.relicOffer[viewState.option]
 local y=layout.height-209
 button('跳过',182,y,168,function()action(J.relic,rev)end)
 button('带走所选仙宝',458,y,205,function()action(J.relic,rev,key)end,key~=nil)
end

local function battleLoot(run,rev)
 local inventory=run.bag or {}
 local full=#inventory>=Items.limit(run)
 heading('战斗奖励',full and '背包已满，可领取金币。' or '选一件道具，或领取金币。')
 local choices=J.rewardOptions(run)
 for i,key in ipairs(choices)do
  local choice=i
  local item=Items.items[key]
  option(i,item.name,item.text,nil,not full and function()switchOption(choice)end or nil)
 end
 local key=choices[viewState.option]
 local y=layout.height-209
 button('领取 8 金币',182,y,183,function()action(J.reward,rev)end)
 button('领取所选道具',458,y,205,function()action(J.reward,rev,key)end,not full and key~=nil)
end

local function treasure(run,rev)
 local options=Treasures.options(run,run.treasure)
 heading(lootTitles[run.treasure],'只能分配给一张卡，确认后不可更换。')
 local y=308
 for i,row in ipairs(options)do
  local choice=i
  local x=i%2==1 and 171 or 469
  button((viewState.option==i and '已选 · ' or '')..row.label,x,y+math.floor((i-1)/2)*60,255,
   function()switchOption(choice)end)
 end
 local row=options[viewState.option]
 if row then
  local detailY=y+math.ceil(#options/2)*60+17
  text(row.item,320,detailY,25,gold)
  if row.detail then text(row.detail,320,detailY+55,20,muted,{width=556,height=65}) end
 end
 button('确认分配',320,layout.height-209,190,function()action(J.treasure,rev,row.index)end,row~=nil)
end

local function camp(run,rev)
 local rules=Relics.combat(run)
 heading('营地','本次停留可以选择一项。')
 if viewState.camp then
  rowsOfCards(run,282,function(index)
   action(J.camp,rev,{kind=viewState.camp,index=index})
  end,function(card)return (viewState.camp=='revive')==(card.hp==0) end)
  button('返回营地',320,layout.height-209,183,function()redraw()end)
 else
  local dead=false
  for _,card in ipairs(run.cards)do if card.hp==0 then dead=true;break end end
  button('休息 · 全队恢复 '..math.max(0,rules.rest/10)..'% 生命',320,310,431,
   function()action(J.camp,rev,{kind='rest'})end)
  button('锻炼 · 一张卡升 '..rules.training..' 级',320,384,431,function()viewState.camp='train';draw()end)
  button('还魂 · 复活一张卡并恢复 30% 生命',320,458,431,
   function()viewState.camp='revive';draw()end,dead)
 end
end

local function merchant(run,rev)
 heading('商人','使用局内金币交易。出售道具请打开背包。')
 local rows=J.shopOptions(run)
 for i,row in ipairs(rows)do
  local choice=i
  local item=Items.items[row.key]
  option(i,item.name..(row.sold and ' · 已售' or ' · '..row.price..' 金币'),item.text,nil,
   not row.sold and function()switchOption(choice)end or nil)
 end
 local row=rows[viewState.option]
 local affordable=row and not row.sold and run.gold>=row.price and #(run.bag or {})<Items.limit(run)
 local y=layout.height-209
 button('离开商店',182,y,168,function()action(J.choice,rev,0)end)
 button('购买所选道具',458,y,205,function()
  prompt('花费 '..row.price..' 局内金币购买 '..Items.items[row.key].name..'？',function()
   action(J.item,rev,{buy=row.key})
  end)
 end,affordable==true)
end

local function eventPage(run,rev)
 local event=Events.at(run)
 heading(event.name,'奇遇')
 local done=run.phase=='eventResult'
 rect(32,280,576,241,panel)
 text(done and event.result or event.story,320,400,22,white,{width=518,height=190})
 if done then
  button('继续行程',320,layout.height-209,184,function()action(J.event,rev,false)end)
 else
  local enabled=event.name~='古墓里的长明灯' or #(run.bag or {})>0
  button(event.choices[1],320,574,440,function()action(J.event,rev,true)end,enabled)
  button('继续赶路',320,layout.height-209,184,function()action(J.event,rev,false)end)
  if not enabled then text('需有一件道具才可进入。',320,617,19,rose) end
 end
end

local function ready(run,rev)
 heading(routeNames[run.battleKind],'战前可查看敌方，并从下方队伍或背包调整。')
 for i,enemy in ipairs(J.enemies(run,run.battleKind))do
  option(i,card_hero_desc[enemy.resID].Name,'生命 '..enemy.hp..'  ·  攻击 '..enemy.atk)
 end
 local y=layout.height-209
 button('返回选路线',182,y,168,function()action(J.cancelFight,rev)end)
 button(fightJob and '正在结算…' or '开始战斗',458,y,205,
  function()action(J.fight,rev)end,not fightJob)
end

local function route(run,rev)
 heading('选择路线','第 '..run.realm..' 难  ·  第 '..run.floor..' / '..J.floors..' 层')
 rowsOfCards(run,280)
 local routes=J.options(run)
 local y=layout.height-238
 for i,kind in ipairs(routes)do
  local choice=kind
  local x=#routes==1 and 320 or (i==1 and 182 or 458)
  button(routeNames[kind],x,y,208,function()action(J.route,rev,choice)end)
 end
end

local phaseViews={route=route,ready=ready,relic=relicOffer,reward=battleLoot,treasure=treasure,camp=camp,shop=merchant,
 event=eventPage,eventResult=eventPage}
local detailViews={team=team,bag=bag,relics=heldRelics}
local function simpleReward(run,rev)
 if run.phase=='chest' then
  local item=Items.items[J.stock(run)]
  heading('沿途宝箱',#(run.bag or {})..' / '..Items.limit(run)..' 格')
  option(1,item.name,item.text)
  local y=layout.height-209
  button('跳过',182,y,168,function()action(J.choice,rev,0)end)
  button('放入背包',458,y,205,function()action(J.choice,rev,1)end,#(run.bag or {})<Items.limit(run))
 else
  heading('整理队伍','选择一张存活卡牌培养后继续行程。')
  rowsOfCards(run,292,function(index)action(J.choice,rev,index)end,function(card)return card.hp>0 end)
 end
end

draw=function()
 if not layer then return end
 layer:removeAllChildrenWithCleanup(true)
 local screen=CCDirector:sharedDirector():getWinSize()
 local scale=math.min(screen.width/width,screen.height/900)
 local root=CCNode:create()
 root:setScale(scale);root:setPosition(ccp((screen.width-width*scale)/2,0))
 layer:addChild(root)
 layout={node=root,height=screen.height/scale}
 local view=J.view(Offline)
 local run=view.run
 local active=run and run.phase~='end' and run.phase~='draft'
 rect(0,0,width,104,panel)
 rect(0,102,width,2,gold)
 text(title,32,42,35,gold,{left=true})
 text('今日剩 '..math.max(0,J.daily-view.used)..' 次',34,78,20,muted,{left=true})
 if active then
  text('金币 '..run.gold..'  ·  胜场 '..run.wins,480,62,22)
  progress(run)
 end
 if not run or run.phase=='end' then lobby(view,run)
 elseif run.phase=='draft' then draft(run,view.serial)
 else
  local renderer=detailViews[viewState.page] or phaseViews[run.phase] or simpleReward
  renderer(run,view.serial)
 end
 toolbar(run,active,view.serial)
end

function U.result(record)
 messagebox:create1(title,record.won and '战斗胜利' or '旅程战败',nil,nil,function()
  FightVedio.watchOver()
 end)
end

function U.open()
 if layer then return true end
 local scene=GetMainScene()
 if not scene then return false end
 layer=CCLayerColor:create(ccc4(ink[1],ink[2],ink[3],255))
 layer:registerScriptTouchHandler(function()return true end,false,-200,true)
 layer:setTouchEnabled(true)
 layer:registerScriptHandler(function(event)
  if event=='cleanup' then
   if fightJob and fightJob.owner==layer then
    if fightJob.running then Work.cancel()else Queue.cancel('journey-fight')end
    fightJob=nil
   end
   layer=nil;layout=nil
  end
 end)
 scene:addChild(layer,(g_order_secondlayer or 200)+2,tag)
 redraw()
 return true
end

function U.back()
 close()
 U.open()
end

return U
