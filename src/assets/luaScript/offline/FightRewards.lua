-- Reuse the original fifteen reward slots; extra rewards get additional pages.
local R={pageSize=15,tag=84701}

function R.items(awards)
  local items={}
  for _,id in ipairs(awards.cards.list) do items[#items+1]={kind='card',id=id,count=1} end
  for _,v in ipairs(awards.jifen.jifenIDs) do items[#items+1]={kind='score',id=v.scoreID,count=v.value} end
  for _,v in ipairs(awards.points.points) do items[#items+1]={kind='score',id=card_cs_pb.ENM_TYPE_WORLD_COMP_POINT_ID,count=v.points} end
  if awards.tb>0 then items[#items+1]={kind='tb',count=awards.tb} end
  return items
end

function R.render(calc)
  local data=calc.offlineRewardPages
  for i=1,R.pageSize do
    local slot=calc['awardsprite'..i]
    assert(slot,'原结算奖励槽位缺失')
    slot:stopAllActions()
    slot:removeChildByTag(R.tag,true)
    local item=data.items[(data.page-1)*R.pageSize+i]
    slot:setVisible(item~=nil)
    if item then
      local node=CCNode:create();slot:addChild(node,1,R.tag)
      local icon
      if item.kind=='card' then
        icon=CommonFunc:GetCardImage({iResID=item.id,eCardSizeType=CardSizeType.Head,withShader=false,withMark=true})
      elseif item.kind=='score' then
        icon=CommonFunc:GetScoreImage({scoreid=item.id,sizeType=ScoreSizeType.Head})
      else icon=CommonFunc:setItemInfo({Type=ItemType.TB,withFrame=true}) end
      if icon then
        local size=slot:getContentSize();icon:setPosition(ccp(size.width/2,size.height/2));node:addChild(icon)
      end
      if item.kind~='card' then
        local count=CCLabelBMFont:create(tostring(item.count),'common/card_lv.fnt')
        count:setPosition(ccp(83,14));count:setAnchorPoint(ccp(1,0.5));node:addChild(count)
      end
    end
  end
  local total=math.ceil(#data.items/R.pageSize)
  local hint=data.page<total and '点击查看下一页' or '点击继续'
  data.label:setString('获得奖励 '..data.page..'/'..total..' 页 · '..hint)
  if Offline then Offline.log('reward page '..data.page..'/'..total..' items='..#data.items) end
end

function R.show(calc,awards)
  local items=R.items(awards)
  if #items<=R.pageSize then return false end
  if not calc.offlineRewardPages then
    local title=calc.spAwardTitle
    local label=CCLabelTTF:create('','Helvetica',20)
    label:setPosition(ccp(title:getPositionX(),title:getPositionY()))
    title:getParent():addChild(label,10)
    calc.offlineRewardPages={items=items,page=1,label=label}
  end
  calc.spAwardTitle:setVisible(false)
  calc.evoItemTextNode:setVisible(false)
  R.render(calc)
  return true
end

function R.nextPage(calc)
  local data=calc.offlineRewardPages
  if not data or data.page*R.pageSize>=#data.items then return false end
  data.page=data.page+1;R.render(calc);return true
end

return R
