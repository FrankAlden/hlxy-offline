-- Quality picker uses original Cocos controls. It sends no protocol and owns no
-- timers/listeners; leaving the sale page destroys the layer and its draft.
local UI={}
local Q=require('offline/SaleQuality')
local function message(s)messagebox:create1('提示',s)end
function UI.close()
 local panel=UI.panel;UI.panel=nil
 if panel then panel.layer:removeFromParentAndCleanup(true)end
end
function UI.open(sell)
 if CardRole.roleData.level<15 then messagebox:create1('等级不足','15级开启');return end
 if UI.panel then return end
 local ok,initial=pcall(Q.scan,Offline,{})
 if not ok then message(tostring(initial));return end
 local scene=GetMainScene();if not scene then return end
 local size=CCDirector:sharedDirector():getWinSize()
 local layer=CCLayerColor:create(ccc4(0,0,0,177));layer:setContentSize(size)
 local panel={layer=layer,choice={},buttons={},result=initial};UI.panel=panel
 layer:registerScriptTouchHandler(function()return true end,false,g_Priority_SecondLayer_Layer_Default,true)
 layer:setTouchEnabled(true)
 layer:registerScriptHandler(function(event)if event=='cleanup'and UI.panel==panel then UI.panel=nil end end)
 local bg=CCLayerColor:create(ccc4(28,66,108,255));bg:setContentSize(CCSizeMake(580,830))
 bg:setPosition(ccp((size.width-580)/2,(size.height-830)/2));layer:addChild(bg)
 local function label(text,y,font)
  local n=CCLabelTTF:create(text,'Helvetica',font or 24);n:setPosition(ccp(290,y));bg:addChild(n);return n
 end
 label('按品质一键出售',790,29)
 label('先选择品质，再查看并确认待售卡牌',756,21)
 local summary=label('',210,22)
 local function button(text,x,y,width,fn)
  local title=CCLabelTTF:create(text,'Helvetica',23)
  local n=CCControlButton:create(title,CCScale9Sprite:createWithSpriteFrameName('list_item_normal.png'))
  n:setPreferredSize(CCSizeMake(width,46));n:setPosition(ccp(x,y))
  n:setTouchPriority(g_Priority_SecondLayer_Button_Default)
  n:addHandleOfControlEvent(function()if UI.panel==panel then fn()end end,CCControlEventTouchUpInside)
  bg:addChild(n);return n
 end
 local function refresh(result)
  if not result then
   local ok,value=pcall(Q.scan,Offline,panel.choice)
   if not ok then UI.close();message(tostring(value));return false end
   result=value
  end
  panel.result=result
  for _,key in ipairs(Q.order)do
   local title=(panel.choice[key]and'[已选] 'or'[未选] ')..Q.labels[key]..'  '..result.counts[key]..'张可出售'
   panel.buttons[key]:setTitleForState(CCString:create(title),CCControlStateNormal)
  end
  summary:setString('共 '..result.count..' 张   预计金币 '..tostring(result.gold))
  return true
 end
 for i,key in ipairs(Q.order)do
  local k=key;panel.buttons[k]=button('',290,704-(i-1)*50,510,function()
   panel.choice[k]=not panel.choice[k];refresh()
  end)
 end
 panel.all=button('全选',158,145,220,function()for _,k in ipairs(Q.order)do panel.choice[k]=true end;refresh()end)
 panel.clear=button('清空',422,145,220,function()panel.choice={};refresh()end)
 panel.cancel=button('取消',158,80,220,UI.close)
 panel.apply=button('查看待售清单',422,80,250,function()
  local ok,result=pcall(Q.apply,Offline,sell,panel.choice)
  if not ok then UI.close();message(tostring(result));return end
  UI.close()
  if result.count==0 then message('没有符合条件的可出售卡牌');return end
  heroSellConfirm:show()
 end)
 -- First open is always unselected; cancel leaves the prior sale draft intact.
 refresh(initial);scene:addChild(layer,g_order_other)
end
return UI
