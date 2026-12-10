-- Owned IDs must not collide with the original client's special buddy ID.
local I={version=2}

function I.highWater(state)
  local enum=card_cs_pb.CARD_SPEC_INST_ID
  local n=0
  for _,v in ipairs(enum.values)do n=math.max(n,v.number)end
  n=math.max(n,state.role.maxCardInstID or 0)
  for _,c in ipairs(state.cards)do n=math.max(n,c.instID)end
  for _,c in ipairs(state.warehouse or {})do n=math.max(n,c.instID)end
  -- Settled drops can refer to cards that have since been consumed.
  for _,c in ipairs(state.fight and state.fight.cards or {})do
    n=math.max(n,c.instID or 0)
  end
  -- Retired instances can still have saved lock/unlock marks. Never allocate
  -- their IDs again, even if an old save's high-water counter was incomplete.
  for key in pairs(state.cardProtection or {})do
    local id=tonumber(key)
    if id and id%1==0 and id>=0 and id<4294967296 then n=math.max(n,id)end
  end
  return n
end

local function highForRequest(state)
  local tx=Offline and Offline.state==state and Offline.taskTransaction
  if not tx then return I.highWater(state)end
  -- Lifetime is exactly one rollback-protected request; reserve/allocate share
  -- the same checked cursor. State replacement or high-water edits recheck.
  local v=tx.cardCursor
  if not v or v.state~=state or v.high~=(state.role.maxCardInstID or 0)then
    v={state=state,high=I.highWater(state)};tx.cardCursor=v
  end
  return v.high
end
local function advance(state,id)
  state.role.maxCardInstID=id
  local tx=Offline and Offline.state==state and Offline.taskTransaction
  if tx and tx.cardCursor then tx.cardCursor.high=id end
end
function I.allocate(state)
  local id=highForRequest(state)+1
  assert(id<4294967296,'卡牌编号已超出原协议范围')
  advance(state,id)
  return id
end

-- A validated batch reserves one contiguous range under the existing request
-- transaction. No cache or additional persisted counter can survive rollback.
function I.reserve(state,count)
  assert(type(count)=='number'and count%1==0 and count>0 and count<4294967296,
    '卡牌批量编号数量无效')
  local first=highForRequest(state)+1
  assert(first+count-1<4294967296,'卡牌编号已超出原协议范围')
  advance(state,first+count-1)
  return first
end

function I.migrate(state)
  if state.cardInstanceVersion==I.version then return false end
  assert(state.cardInstanceVersion==nil or state.cardInstanceVersion==1,
    '卡牌编号存档版本不支持')
  local buddy=card_cs_pb.FIGHT_BUDDY
  local target
  for _,c in ipairs(state.cards)do
    if c.instID==buddy then assert(not target,'重复的旧卡牌编号');target=c end
  end
  -- Older login replies always selected card 2; preserve that leader unless a
  -- subsequently saved team selection already provides the authoritative ID.
  local leader=state.leader or 2
  if target then
    local id=I.allocate(state);target.instID=id
    local inTeam=false;local occupied={};local members={}
    for _,m in ipairs(state.team)do
      members[m.instID]=true;occupied[m.arrayPos]=true
      if m.instID==buddy then m.instID=id;inTeam=true end
    end
    if leader==buddy then leader=id end
    -- v17's first starter was filtered from the submitted formation. Restore
    -- it only for that identifiable three-starter profile with the other two
    -- original instances still forming the entire team; don't fill other teams.
    local restored=false
    if not inTeam and state.starterProfileVersion==1 and state.newGameReset
      and state.newGameReset.id=='newgame-20260905-v17'
      and #state.team==2 and members[2] and members[3] then
      require('restable/card_init')
      if target.resID==card_init[0].Card[1].ID then
        for pos=1,6 do if not occupied[pos] then
          state.team[#state.team+1]={instID=id,arrayPos=pos,gid=state.role.gid}
          restored=true;break
        end end
      end
    end
    local run=state.fight
    if run then
      -- A max-preset fight may already have interpreted instance 1 as the
      -- buddy placeholder in its frozen formation.  It cannot be resumed
      -- safely after renumbering; completed missions and inventory remain.
      if state.maxPreset then state.fight=nil;run=nil end
    end
    if run then
      if run.hp and run.hp[tostring(buddy)]~=nil then
        run.hp[tostring(id)]=run.hp[tostring(buddy)];run.hp[tostring(buddy)]=nil
      end
      for _,drop in ipairs(run.cards or {})do if drop.instID==buddy then drop.instID=id end end
      for _,drop in pairs(run.kills or {})do if drop.instID==buddy then drop.instID=id end end
      for _,result in pairs(run.results or {})do
        for _,dead in ipairs(result.deadCards and result.deadCards.insts or {})do
          if dead.camp==0 and dead.instID==buddy then dead.instID=id end
        end
      end
    end
    state.cardInstanceRepair={oldID=buddy,newID=id,restoredStarter=restored}
  end
  local found=false
  for _,m in ipairs(state.team)do if m.instID==leader then found=true end end
  state.leader=found and leader or (state.team[1] and state.team[1].instID or 0)
  state.role.maxCardInstID=I.highWater(state)
  state.cardInstanceVersion=I.version
  return true
end

return I
