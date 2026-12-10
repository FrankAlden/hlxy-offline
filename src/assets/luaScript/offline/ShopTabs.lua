-- Reflow the five original CCB tab buttons; keep original textures/callbacks.
local S={}
function S.install(ui)
 local menu=ui.BtnGod:getParent();local children=menu:getChildren()
 assert(children and children:count()==6,'商店原始页签结构不匹配')
 local indices={0,1,2,4,5}
 local highlights={ui.tabLottery_4,ui.tabGod_4,ui.tabStar_4,ui.tabStore_4,ui.tabPay_4}
 for i,index in ipairs(indices)do
  local button=tolua.cast(children:objectAtIndex(index),'CCMenuItemImage')
  button:setVisible(true);button:setPosition(ccp(80+(i-1)*120,29));button:setScaleX(0.8)
  local mark=assert(highlights[i]);mark:setPosition(ccp(80+(i-1)*120,29));mark:setScaleX(0.8)
 end
 ui.tab_3:setVisible(false);ui.tab_4:setVisible(true);ui.BtnLiuli:setVisible(false)
end
return S
