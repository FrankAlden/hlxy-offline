-- Original two-column CCB/TableView presentation; rows are virtualized by the
-- native table. No card inventory or training state is stored in scene nodes.
local M=require('offline/FofaList')
local V={metrics={rows=0,items=0,renders=0,reloads=0,refreshes=0}}
local views=setmetatable({},{__mode='k'})
local function resetSelection(v)
  if v.selected then v.selected.node:setScale(1)end
  v.selected=nil
end
local function clear(slot)
  slot.id=nil;slot.resID=nil;slot.owned=false;slot.node:setVisible(false);slot.node:setScale(1);slot.node:setGray(false)
  slot.node:removeChildByTag(49101,true);slot.node:removeChildByTag(49102,true)
  local o=slot.owner
  for _,key in ipairs({'lblName','lblDesc1','lblDesc2'})do if o[key]then o[key]:setString('')end end
  if o.lblDesc2 then o.lblDesc2:setColor(ccc3(255,0,0))end
  if o.spTextBK then o.spTextBK:setVisible(false)end
  if o.spRedDot then o.spRedDot:setVisible(false)end
end
local function render(slot,e)
  clear(slot);if not e then return end
  slot.node:setVisible(true);slot.id=e.id;slot.resID=e.resID;slot.owned=e.owned
  local o=slot.owner;local item=slot.node
  if o.lblName then o.lblName:setString(e.name)end
  assert(not e.error,e.error)
  local image=CommonFunc:GetCardImage({iResID=e.resID,eCardSizeType=CardSizeType.Head,withShader=false,
    withLv=false,withMark=false,withFrame=false,withGold=false,withOutDraw=true})
  assert(image,'card image '..tostring(e.resID))
  image:setPosition(ccp(70,105))
  local frame=CCSprite:create(e.owned and 'equipNew/equip_card_have.png'or'equipNew/equip_card_nohave.png')
  assert(frame,'character frame');image:addChild(frame);item:addChild(image,0,49101)
  if e.sealed then
    if o.lblDesc2 then o.lblDesc2:setString('封印中')end;item:setGray(true)
  elseif not e.open then
    if o.lblDesc2 then o.lblDesc2:setString('锁定中')end
  else
    if o.lblDesc1 then o.lblDesc1:setString(e.level==MAX_FOFA_LEVEL and '境界：已满重'or'境界：')end
    if o.spTextBK then o.spTextBK:setVisible(true)end
    local d=fofa_level_desc[e.level]
    if d and o.lblDesc2 then o.lblDesc2:setColor(FofaLevelColor[d.Color]);o.lblDesc2:setString(string.format('第%d重 %s',e.level,d.Name))end
  end
  if e.level<MAX_FOFA_LEVEL and e.book~=0 and e.need>0 then
    local icon=CommonFunc:GetScoreImage({scoreid=e.book,sizeType=EquipSizeType.Head,withFrame=true,count=e.have})
    assert(icon,'book image '..tostring(e.book));icon:setPosition(235,50);icon:setScale(0.6);item:addChild(icon,0,49102)
  end
  if o.spRedDot then o.spRedDot:setVisible(e.red)end
end
local function paint(slot,e)
  local ok,why=pcall(render,slot,e)
  if not ok then
    -- Isolate only this visual entry. Keep an actionable, deduplicated record;
    -- do not catch the whole row or invent a successful training operation.
    local id=e and e.id or '?';M.diagnostic(id,'list resource',why)
    clear(slot);slot.node:setVisible(true)
    if slot.owner.lblName then slot.owner.lblName:setString(e and e.name or '')end
    if slot.owner.lblDesc2 then slot.owner.lblDesc2:setString('资源缺失')end
  end
  V.metrics.renders=V.metrics.renders+1
end
local function newSlot(cell,i)
  local owner={};local key='fofa_list_row_slot';ccb[key]=owner
  local ok,node=pcall(CCBReaderLoad,'fofa_character_item.ccbi',CCBProxy:create(),true,key)
  ccb[key]=nil
  if not ok or not node then
    M.diagnostic('row','fofa_character_item.ccbi',ok and '节点为空'or node)
    node=CCSprite:create();assert(node,'佛法列表节点创建失败')
    owner.lblDesc2=CCLabelTTF:create('资源缺失','Arial',18);node:addChild(owner.lblDesc2)
    node:setContentSize(CCSizeMake(280,159))
  end
  node=tolua.cast(node,'CCSprite');local size=node:getContentSize()
  node:setPositionX(i*280-size.width/2);node:setPositionY(size.height/2);cell:addChild(node,0,i)
  V.metrics.items=V.metrics.items+1
  return {node=node,owner=owner}
end
function V.create()
  M.flush()
  -- Cocos owns the native cells, not their Lua wrappers. Weak keys let GC
  -- discard the row map while the cell remains on screen: refresh/taps then
  -- do nothing until scrolling calls cellAtIndex again. Keep wrappers until
  -- this view is released; the native recycled-cell pool stays bounded.
  local v={cells={}}
  local function handler(fn,tableview,a,b)
    if fn=='numberOfCells'then return math.ceil(M.size()/2)end
    if fn=='cellSize'then return CCSizeMake(555,159)end
    if fn=='cellAtIndex'then
      local cell=b or CCTableViewCell:create();local row=v.cells[cell]
      if not row then row={newSlot(cell,1),newSlot(cell,2)};v.cells[cell]=row;V.metrics.rows=V.metrics.rows+1 end
      resetSelection(v);row.index=a;cell:setPositionY(-5)
      for i=1,2 do paint(row[i],M.at(a*2+i))end
      return cell
    end
    local row=v.cells[a]
    if fn=='cellTouchBegan'and row then
      resetSelection(v)
      local pt=CCDirector:sharedDirector():convertToGL(b:getLocationInView());pt=a:convertToNodeSpace(ccp(pt.x,pt.y))
      for i=1,2 do local s=row[i]
        if s.owned and s.id and s.node:boundingBox():containsPoint(pt)then
          v.selected={node=s.node,id=s.id,slot=s};s.node:setScale(0.9);break
        end
      end
    elseif fn=='cellTouched'then
      local selected=v.selected;resetSelection(v)
      if selected then
        M.flush();local e=M.get(selected.id)
        if selected.slot.id==selected.id and e and e.owned and not e.error then FofaDetailUI.showUI(e.resID)end
      end
    elseif fn=='cellUnhighlight'or fn=='scroll'then resetSelection(v)end
    return true
  end
  local list=CreateTableView2({width=580,height=580},{x=-280,y=-277},ScrossBarFileName,handler)
  if not list then return end
  views[list]=v;v.list=list;list:setNeedDelay(true)
  local function changed(ids,reordered)
    resetSelection(v);V.metrics.refreshes=V.metrics.refreshes+1
    if reordered then V.metrics.reloads=V.metrics.reloads+1;list:reloadData_NoMove();return end
    for _,row in pairs(v.cells)do for i=1,2 do local s=row[i]
      if s.id and ids[s.id]then paint(s,M.get(s.id))end
    end end
  end
  -- Subscribe before the native enter callback; cleanup removes the sole link.
  M.subscribe(list,changed)
  list:registerScriptHandler(function(tag)
    if tag=='cleanup'then V.release(list)
      if FofaCharacterUI.list==list then FofaCharacterUI.list=nil end
    elseif tag=='enter'then M.flush()end
  end)
  return list
end
function V.release(list)
  if not list then return end
  M.unsubscribe(list);local v=views[list]
  if v then resetSelection(v);v.cells={};v.list=nil;views[list]=nil end
end
function V.refresh()M.flush()end
return V
