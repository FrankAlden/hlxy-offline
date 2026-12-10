-- No gameplay capacity ceiling. Integer protocol fields use a display sentinel;
-- lists, grants and transfers never allocate/check that many slots.
local V={version=1,protocolCapacity=2147483647}

function V.migrate(state)
  local changed=false
  if state.warehouse==nil then state.warehouse={};changed=true end
  assert(type(state.warehouse)=='table','仓库存档格式无效')
  if state.inventoryVersion==nil then state.inventoryVersion=V.version;changed=true end
  assert(state.inventoryVersion==V.version,'仓库存档版本不支持')
  V.index(state)
  return changed
end

function V.index(state)
  local found={}
  for _,location in ipairs({'cards','warehouse'})do
    for _,card in ipairs(state[location] or {})do
      assert(not found[card.instID],'卡牌实例同时存在于多处，已停止操作')
      found[card.instID]={card=card,location=location}
    end
  end
  return found
end

function V.role(role)
  local out={};for k,v in pairs(role)do out[k]=v end
  out.bagLimit=V.protocolCapacity;out.storageLimit=V.protocolCapacity
  return out
end

function V.teamCost(state,members)
  local index=require('offline/CardIndex')
  local total=0
  for _,m in ipairs(members)do
    local c=assert(index.find(state,m.instID,'cards'),'上阵卡牌不在背包中')
    total=total+assert(card_hero_desc[c.resID],'上阵卡牌配置不存在').NeedReput
  end
  assert(total<=state.role.leaderShip,'队伍总领导力超过当前上限')
  return total
end

function V.move(O,req)
  local p=card_cs_pb;local save=req.cmd==p.STORAGE_SAVE
  assert(save or req.cmd==p.STORAGE_GET,'仓库存取操作无效')
  local field=save and 'save' or 'get';local other=save and 'get' or 'save'
  assert(#req[other].instList==0,'仓库存取方向冲突')
  local ids=req[field].instList
  assert(#ids>0,'请先选择需要移动的卡牌')
  local from,to=save and 'cards' or 'warehouse',save and 'warehouse' or 'cards'
  local index=V.index(O.state);local selected={};local reply={};local moved=false
  for _,id in ipairs(ids)do
    assert(not selected[id],'仓库存取卡牌实例重复')
    local entry=assert(index[id],'仓库存取卡牌不存在')
    if save then
      for _,m in ipairs(O.state.team)do assert(m.instID~=id,'上阵卡牌不能存入仓库')end
      assert(O.state.leader~=id,'队长不能存入仓库')
      assert(not O.isCardInOtherTeam(id),'其他队伍或防守队伍中的卡牌不能存入仓库')
      -- Original storage permits locked cards: moving is not consuming them.
    end
    selected[id]=true;reply[#reply+1]=id
    if entry.location==from then moved=true end
  end
  local response=O.response(p.STORAGE,'storage',{cmd=req.cmd,err=0,[field]={instList=reply}})
  if moved then
    local kept={};local destination={}
    for _,c in ipairs(O.state[to])do destination[#destination+1]=c end
    for _,c in ipairs(O.state[from])do
      if selected[c.instID]then destination[#destination+1]=c else kept[#kept+1]=c end
    end
    O.state[from]=kept;O.state[to]=destination
    O.save()
  end
  O.emit(response)
end

function V.install(O)
  -- Original protobuf has no request nonce. The in-process transport preserves
  -- successful request object identity, even across a later opposite move.
  local dispatch=O.dispatch;local completed=setmetatable({},{__mode='k'})
  function O.dispatch(req)
    if req.msg2s.type~=card_cs_pb.STORAGE then return dispatch(req)end
    local cached=completed[req]
    if cached then O.emit(cached);return end
    local count=#O.pending
    dispatch(req) -- Record only after the entire transaction has committed.
    for n=count+1,#O.pending do
      if O.pending[n].msg2c.type==card_cs_pb.STORAGE then completed[req]=O.pending[n];break end
    end
  end
end

function V.acceptResponse(msg)
  if msg.eno~=0 or msg.msg2c.storage.err~=0 then return true end
  local reply=msg.msg2c.storage
  local save=reply.cmd==card_cs_pb.STORAGE_SAVE
  local destination=save and 'warehouse' or 'cards'
  local ids=reply[save and 'save' or 'get'].instList
  -- A delayed/replayed response must not reverse a newer committed move.
  local state=Offline and Offline.state
  if state then
    local present={};for _,c in ipairs(state[destination] or {})do present[c.instID]=true end
    for _,id in ipairs(ids)do if not present[id]then return false end end
  end
  return true
end

return V
