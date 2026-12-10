-- One account view invalidated by tower notices, never by unrelated balances.
local V={revision=0}
local cache
local cells=setmetatable({},{__mode='k'})
function V.sameProgress(a,b)
 if not a then return false end
 for _,key in ipairs({'star','FightNum','Award','DefendIdx','Finished'})do if a[key]~=b[key]then return false end end
 return true
end
function V.invalidate()V.revision=V.revision+1;cache=nil end
function V.release()cells=setmetatable({},{__mode='k'})end
function V.view()
 if cache then return cache end
 local out={rows={},byID={},levels={},openCount=0,award=false,revision=V.revision}
 local list=TowerModel.eliteIDList
 local prefix=true
 for i,id in ipairs(list)do
  local d=TowerModel.eliteInfoList[id];local pre=TowerModel.normalInfoList[d.PrevMissionID]
  local open=Offline and require('offline/BeginnerAccess').enabled(Offline.state)or pre and(pre.star or 0)>0 or false
  local row={id=id,name=d.MissionName,previous=d.PrevMissionID,open=open,finished=d.Finished or 0,
   fightNum=d.FightNum or 0,award=d.Award or 0,defendIdx=d.DefendIdx or 0,star=d.star or 0}
  out.rows[i]=row;out.byID[id]=row;out.levels[id]=i
  if prefix and open then out.openCount=out.openCount+1 else prefix=false end
  if row.finished>0 and row.award==0 then out.award=true end
 end
 out.count=math.min(#list,math.max(5,out.openCount+1))
 out.nextID=list[out.openCount+1];cache=out;return out
end
function V.rowForCell(index)local v=V.view();return v.rows[v.count-index],v.count-index end
function V.bound(cell)return cells[cell]and cells[cell].id end
local function texture(node,path,old)
 if old~=path then node:setTexture(CCTextureCache:sharedTextureCache():addImage(path))end
 return path
end
function V.paint(cell,index,itemPos,itemBgPos,tag)
 local row,order=V.rowForCell(index);local b=cells[cell]
 if not row then if b then for _,n in ipairs({b.bg,b.label,b.pass,b.stairs,b.star1,b.star2,b.star3})do n:setVisible(false)end;b.id=nil;b.signature=nil end;return end
 if not b then
  b={bg=CCSprite:create('tower/select_enable.png'),label=CCLabelTTF:create('', 'Helvetica',24),
   pass=CCSprite:create('tower/pass.png'),stairs=CCSprite:create('tower/tower_stair.png')}
  for j=1,3 do b['star'..j]=CCSprite:create('LevelSelect/starback.png')end
  cell:addChild(b.bg,-1,tag);cell:addChild(b.label,0);cell:addChild(b.pass,1);cell:addChild(b.stairs,-2)
  for j=1,3 do cell:addChild(b['star'..j],1)end;cells[cell]=b
 end
 b.id=row.id;b.index=index
 local side=(order+1)%2+1;local pos=itemPos[side];local bg=itemBgPos[side]
 local signature=table.concat({row.id,row.name,tostring(row.open),row.finished,row.star,order},':')
 if b.signature==signature then return end;b.signature=signature
 b.bgPath=texture(b.bg,row.open and 'tower/select_enable.png'or 'tower/select_disable.png',b.bgPath)
 b.stairPath=texture(b.stairs,row.open and 'tower/tower_stair.png'or 'tower/tower_stair_disabled.png',b.stairPath)
 b.bg:setVisible(true);b.bg:setScale(1);b.label:setVisible(true);b.label:setString(row.name)
 b.bg:setPosition(ccp(pos.x,pos.y));b.label:setPosition(ccp(pos.x,pos.y-47));b.pass:setPosition(ccp(pos.x+30,pos.y))
 b.pass:setVisible(row.finished>0);b.stairs:setVisible(order~=1);b.stairs:setPosition(ccp(bg.x,bg.y));b.stairs:setFlipX(bg.flipX)
 b.starPath=b.starPath or{}
 for j=1,3 do local sp=b['star'..j]
  b.starPath[j]=texture(sp,j<=row.star and'LevelSelect/star.png'or'LevelSelect/starback.png',b.starPath[j])
  sp:setPosition(ccp(pos.x-80+j*40,pos.y-80));sp:setVisible(true)
 end
end
function V.repaint(itemPos,itemBgPos,tag)
 for cell,b in pairs(cells)do if b.index then V.paint(cell,b.index,itemPos,itemBgPos,tag)end end
end
return V
