local U = {}
local P = require('offline/PeachEvolution')

local function button(parent,text,x,y,width,action)
  local title = CCLabelTTF:create(text,'Arial',20)
  local background = CCScale9Sprite:create('image/config/system/btn_guest_login.png')
  local control = CCControlButton:create(title,background)
  control:setPreferredSize(CCSizeMake(width,42))
  control:setPosition(ccp(x,y))
  control:setTouchPriority(g_Priority_FirstLayer_Button_Default)
  control:addHandleOfControlEvent(action,CCControlEventTouchUpInside)
  parent:addChild(control,10)
end

local function evolve(id)
  local q = P.quote(Offline,id)
  if q.limit == 0 then
    messagebox:create1('桃子一键进化','可用蟠桃或金币不足')
    return
  end
  local text = string.format('消耗 %s ×%d、金币 %d，进化为 %s ×%d？',
    card_hero_desc[q.source].Name,q.per*q.limit,q.gold*q.limit,card_hero_desc[id].Name,q.limit)
  messagebox:create4('桃子一键进化',text,function()
    local req = card_cs_pb.CltPkgBody()
    req.msg2s.type = card_cs_pb.COMPOSE
    local compose = req.msg2s.compose
    compose.ID = id
    compose.num = 0
    compose.numReplacer = 0
    compose.count = q.limit
    NetEngine:SendMsgToSvr(req)
  end)
end

function U.attach(layer)
  local size = CCDirector:sharedDirector():getWinSize()
  local panel
  button(layer,'桃子一键进化',size.width*0.74,size.height*0.77,154,function()
    if panel then panel:setVisible(not panel:isVisible());return end
    panel = CCNode:create()
    layer:addChild(panel,11)
    for i,id in ipairs(P.targets) do
      button(panel,card_hero_desc[id].Name,size.width*0.74,size.height*0.77-i*45,154,function()
        if not panel:isVisible() then return end
        panel:setVisible(false)
        evolve(id)
      end)
    end
  end)
end

return U
