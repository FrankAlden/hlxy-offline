local UI={};local B=require('offline/DecomposeBatch')
function UI.close()
 local panel=UI.panel;UI.panel=nil;if panel then panel.layer:removeFromParentAndCleanup(true)end
end
local function message(text)messagebox:create1('拆解',text)end
local function frame(title)
 UI.close();local size=CCDirector:sharedDirector():getWinSize()
 local layer=CCLayerColor:create(ccc4(0,0,0,177));layer:setContentSize(size)
 local panel={layer=layer};UI.panel=panel
 layer:registerScriptTouchHandler(function()return true end,false,g_Priority_SecondLayer_Layer_Default,true);layer:setTouchEnabled(true)
 layer:registerScriptHandler(function(event)if event=='cleanup'and UI.panel==panel then UI.panel=nil end end)
 local bg=CCLayerColor:create(ccc4(28,66,108,255));bg:setContentSize(CCSizeMake(580,830));bg:setPosition(ccp((size.width-580)/2,(size.height-830)/2));layer:addChild(bg)
 local function label(text,y,font)
  local n=CCLabelTTF:create(text,'Helvetica',font or 23);n:setPosition(ccp(290,y));bg:addChild(n);return n
 end
 local function button(text,x,y,width,fn)
  local n=CCControlButton:create(CCLabelTTF:create(text,'Helvetica',23),CCScale9Sprite:createWithSpriteFrameName('list_item_normal.png'))
  n:setPreferredSize(CCSizeMake(width,46));n:setPosition(ccp(x,y));n:setTouchPriority(g_Priority_SecondLayer_Button_Default)
  n:addHandleOfControlEvent(function()if UI.panel==panel then fn()end end,CCControlEventTouchUpInside);bg:addChild(n);return n
 end
 label(title,790,28);GetMainScene():addChild(layer,g_order_other)
 return panel,bg,label,button
end
function UI.review(result)
 local panel,bg,label,button=frame('确认批量拆解清单')
 panel.selected={};for _,id in ipairs(result.ids)do panel.selected[id]=true end
 panel.result=result
 local summary=label('',747,21);local rewards=label('',714,21)
 label('点击卡牌取消选择，再点可重新选中',680,20)
 local function summaryText()
  local r=panel.result
  summary:setString('已选'..r.count..'张，消耗'..r.by..'金币、'..r.tb..'钻石')
  rewards:setString('获得'..r.score..'万能碎片，返还'..r.returned..'张卡牌')
 end
 local function draw(cell,index)
  cell:removeAllChildrenWithCleanup(true)
  local row=result.rows[index+1];local h=card_hero_desc[row.resID]
  local active=panel.result.review[row.id]~=nil
  local mark=active and'[已选] 'or(panel.selected[row.id]and'[条件不足] 'or'[未选] ')
  local name=(h.HasGoldenBox==1 and'金边·'or'')..h.Name
  local text=mark..name..' '..row.level..'级  #'..row.id..string.char(10)
   ..'消耗'..row.by..'金币、'..row.tb..'钻石'..string.char(10)
   ..'返'..row.returned..'张卡、'..row.score..'碎片'
  local n=CCLabelTTF:create(text,'Helvetica',19);n:setAnchorPoint(ccp(0,0.5));n:setPosition(ccp(5,49))
  if not active then n:setColor(ccc3(160,160,160))end
  cell:addChild(n)
 end
 local function event(fn,view,index,cell)
  if fn=='numberOfCells'then return #result.rows end
  if fn=='cellSize'then return CCSizeMake(530,98)end
  if fn=='cellAtIndex'then
   cell=cell or CCTableViewCell:create();draw(cell,index);return cell
  end
  if fn=='cellTouched'and index and UI.panel==panel then
   local row=result.rows[index:getIdx()+1];if not row then return end
   local old=panel.selected[row.id];panel.selected[row.id]=not old
   local ok,value=pcall(B.select,Offline,result.ids,panel.selected)
   if not ok then panel.selected[row.id]=old;message(tostring(value));return end
   panel.result=value;summaryText()
   -- Update visible rows without resetting the scroll position.
   for i=0,#result.rows-1 do local visible=view:cellAtIndex(i);if visible then draw(visible,i)end end
  end
 end
 local list=CreateTableView2({width=530,height=490},{x=25,y=165},ScrossBarFileName,event)
 if list then list:setTouchPriority(g_Priority_SecondLayer_List);bg:addChild(list)end
 summaryText()
 button('取消',155,80,220,UI.close)
 button('确认批量拆解',420,80,250,function()
  if panel.result.count==0 then message('请至少选择一张可拆解卡牌');return end
  local reviewed=panel.result
  UI.close();local ok,err=pcall(B.request,Offline,reviewed);if not ok then message(tostring(err))end
 end)
end
function UI.open()
 if UI.panel then return end
 local panel,bg,label,button=frame('按品质一键筛选拆解')
 panel.choice={};panel.buttons={}
 label('已上阵、锁定及条件保留卡不会被拆解',742,21)
 label('神卡：初级60碎片，进阶退回初级卡',710,20)
 local summary=label('',385,21);local skipped=label('',343,19)
 local function refresh()
  local ok,result=pcall(B.scan,Offline,panel.choice)
  if not ok then UI.close();message(tostring(result));return end
  panel.result=result
  for _,key in ipairs(B.order)do panel.buttons[key]:setTitleForState(CCString:create((panel.choice[key]and'[已选] 'or'[未选] ')..B.labels[key]..' '..result.counts[key]..'张可拆解'),CCControlStateNormal)end
  summary:setString('共'..result.count..'张，消耗'..result.by..'金币、'..result.tb..'钻石')
  skipped:setString(result.skipped>0 and('已保留'..result.skipped..'张：资源不足或条件卡需要保留')or('预计获得'..result.score..'碎片，返还'..result.returned..'张卡'))
 end
 for i,key in ipairs(B.order)do local k=key;panel.buttons[k]=button('',290,665-(i-1)*76,510,function()panel.choice[k]=not panel.choice[k];refresh()end)end
 button('全选',155,230,220,function()for _,key in ipairs(B.order)do panel.choice[key]=true end;refresh()end)
 button('清空',420,230,220,function()panel.choice={};refresh()end)
 button('取消',155,80,220,UI.close)
 button('查看拆解清单',420,80,250,function()
  local ok,result=pcall(B.scan,Offline,panel.choice)
  if not ok then UI.close();message(tostring(result));return end
  if result.count==0 then message('没有符合条件的可拆解卡牌');return end
  UI.review(result)
 end)
 refresh()
end
function UI.install(view)
 local button=CCControlButton:create(CCLabelTTF:create('一键筛选','Helvetica',21),CCScale9Sprite:createWithSpriteFrameName('list_item_normal.png'))
 button:setPreferredSize(CCSizeMake(155,42));button:setPosition(ccp(210,-250));button:setTouchPriority(g_Priority_FirstLayer_Button_Default)
 button:addHandleOfControlEvent(UI.open,CCControlEventTouchUpInside)
 view.nodeList:getParent():addChild(button,20);UI.entry=button;UI.sync()
end
function UI.sync()
 if UI.entry then UI.entry:setVisible(g_FragmentLabel==tagFragmentLabel.Split)end
 if g_FragmentLabel~=tagFragmentLabel.Split then UI.close()end
end
function UI.release()UI.close();UI.entry=nil end
return UI
