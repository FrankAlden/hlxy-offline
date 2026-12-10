-- Reuse the stock stage-up button's clear edge strips, with native labels.
-- Both equipment actions share the same fixed rectangle, title and state skin.
local B={width=120,height=48}
local views=setmetatable({},{__mode='k'})
local function face(path)
  local texture=assert(CCTextureCache:sharedTextureCache():addImage(path))
  local root=CCNode:create()
  root:setPosition(ccp(B.width/2,B.height/2))
  local function part(x,w,px,scale)
    local image=CCSprite:createWithTexture(texture,CCRectMake(x,0,w,48))
    image:setPosition(ccp(px,0))
    if scale then image:setScaleX(scale)end
    root:addChild(image)
  end
  part(0,12,-B.width/2+6);part(16,1,0,B.width-24);part(94,12,B.width/2-6)
  return root
end
function B.apply(button,title)
  if views[button]then return end
  local states={CCControlStateNormal,CCControlStateHighlighted,CCControlStateDisabled}
  for _,state in ipairs(states)do
    local background=button:getBackgroundSpriteForState(state)
    if background then background:setOpacity(0)end
    button:setTitleForState(CCString:create(title),state)
    button:setTitleColorForState(ccc3(255,255,255),state)
  end
  local label=CCLabelTTF:create(title,'Helvetica',24)
  label:enableShadow(CCSizeMake(1,-2),0.6,1)
  button:setTitleLabelForState(label,CCControlStateNormal)
  button:setMargins(0,0)
  button:setPreferredSize(CCSizeMake(B.width,B.height))
  local normal=face('equipNew/equip_upstage.png')
  local disabled=face('equipNew/equip_upstage_disable.png')
  button:addChild(normal,-2);button:addChild(disabled,-2)
  disabled:setVisible(false)
  views[button]={normal=normal,disabled=disabled}
end
function B.create(title)
  local label=CCLabelTTF:create(title,'Helvetica',24)
  local background=CCScale9Sprite:create('equipNew/equip_upstage.png')
  local button=CCControlButton:create(label,background)
  B.apply(button,title)
  return button
end
function B.setEnabled(button,enabled)
  button:setEnabled(enabled)
  local v=views[button]
  if v then v.normal:setVisible(enabled);v.disabled:setVisible(not enabled)end
end
return B
