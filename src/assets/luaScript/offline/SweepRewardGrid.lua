-- Presentation only. Never truncate or change the actual sweep grants.
local G={columns=9}
function G.items(drops)
 local out={}
 for kind,value in pairs(drops or{})do
  if kind==ItemType.CARD then
   local counts={};for _,id in ipairs(value)do counts[id]=(counts[id]or 0)+1 end
   for id,n in pairs(counts)do out[#out+1]={kind=kind,id=id,count=n}end
  elseif kind==ItemType.POINTS_TYPE then
   for id,n in pairs(value)do if n>0 then out[#out+1]={kind=kind,id=id,count=n}end end
  elseif type(value)=='number'and value>0 then
   out[#out+1]={kind=kind,id=kind,count=value}
  end
 end
 table.sort(out,function(a,b)if a.kind==b.kind then return a.id<b.id end;return a.kind<b.kind end)
 return out
end
function G.show(parent,drops)
 local items=G.items(drops)
 local function event(fn,view,index,cell)
  if fn=='numberOfCells'then return math.ceil(#items/G.columns)end
  if fn=='cellSize'then return CCSizeMake(540,57)end
  if fn=='cellAtIndex'then
   cell=cell or CCTableViewCell:create();cell:removeAllChildrenWithCleanup(true)
   for column=1,G.columns do
    local item=items[index*G.columns+column];if not item then break end
    local node=CCNode:create();node:setPosition(ccp((column-1)*60+30,28));node:setScale(0.6);cell:addChild(node)
    local bg=CCSprite:create('image/fightcalc/dropitembk.png');if bg then node:addChild(bg)end
    local icon
    if item.kind==ItemType.CARD then
     icon=CommonFunc:GetCardImage({iResID=item.id,eCardSizeType=CardSizeType.Head,withShader=false,withMark=true})
    else
     local param={Type=item.kind,withFrame=true}
     if item.kind==ItemType.POINTS_TYPE then param.ResID=item.id end
     if item.kind==card_cs_pb.FRACTION_REPLACER_ID then param.Type=ItemType.SCORE;param.ResID=item.id end
     icon=CommonFunc:setItemInfo(param)
    end
    if icon then node:addChild(icon)end
    local num=CCLabelBMFont:create(tostring(item.count),'common/card_lv.fnt')
    num:setPosition(ccp(38,-34));num:setAnchorPoint(ccp(1,0.5));node:addChild(num)
   end
   return cell
  end
 end
 local list=CreateTableView2({width=540,height=114},{x=-270,y=67},ScrossBarFileName,event)
 if list then list:setTouchPriority(g_Priority_SecondLayer_List);parent:addChild(list)end
 return items
end
return G
