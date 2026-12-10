-- Auction preview only: never put these items into the direct awards protocol.
local V={tag=84715}
function V.data(O,result)
 local G=require('offline/LocalGuild')
 if not O or not O.state or not G.isMission(result.missionID)then return end
 if result.winnerCamp~=result.selfCamp then return {text='挑战未通关，尚未生成竞拍装备。'}end
 local d=card_pworld_desc[result.missionID]
 if result.fightCount<#d.Rounds then return {text='本波已完成；通关全部六波后，装备进入帮派竞拍。'}end
 local run=O.state.fight
 if not run or not run.localGuild or run.id~=result.missionID then return {text='通关装备进入帮派竞拍，不直接发放到背包。'}end
 for _,a in ipairs(O.state.localGuild.auctions)do
  if a.mission==run.id and a.cycle==run.cycle then
   local desc=card_scoredesc[a.resID]
   return {id=a.resID,count=a.num,text=desc.Name..' ×'..a.num..'\n已进入帮派竞拍，竞得后发到背包。'}
  end
 end
 return {text='通关装备进入帮派竞拍，不直接发放到背包。'}
end
function V.show(calc,result)
 local data=V.data(Offline,result);if not data then return false end
 local panel=calc.awardpanel;panel:removeChildByTag(V.tag,true)
 local node=CCNode:create();panel:addChild(node,10,V.tag)
 for i=1,15 do local slot=calc['awardsprite'..i];if slot then slot:setVisible(false)end end
 calc.evoItemTextNode:setVisible(false)
 local title=calc.spAwardTitle
 title:setVisible(false)
 local p=panel:convertToNodeSpace(title:getParent():convertToWorldSpace(ccp(title:getPositionX(),title:getPositionY())))
 local heading=CCLabelTTF:create('竞拍奖励（尚未领取）','Helvetica',20)
 heading:setPosition(p);node:addChild(heading)
 if data.id then
  local icon=CommonFunc:GetScoreImage({scoreid=data.id,sizeType=ScoreSizeType.Head})
  if icon then icon:setPosition(ccp(p.x,p.y-80));node:addChild(icon)end
 end
 local label=CCLabelTTF:create(data.text,'Helvetica',20)
 label:setDimensions(CCSizeMake(500,90));label:setPosition(ccp(p.x,p.y-(data.id and 160 or 80)))
 node:addChild(label);return true
end
return V
