-- create() is the ordinary absent-save initializer. apply() remains inert in
-- ordinary builds; only a separately requested reset artifact supplies a token.
-- The token and new game are committed together, so restarting never resets again.
local N={requestID='normal-opening-v133',profileVersion=1}

local function read(path)
  local f=io.open(path,'rb');if not f then return nil end
  local s=f:read('*a');assert(f:close(),'重置备份读取关闭失败');return s
end

local function backup(O,source)
  local raw=read(source)
  if not raw then return nil end
  local path=O.path()..'.before-'..N.requestID
  local existing=read(path)
  if existing then
    assert(existing==raw,'已有重置备份与当前存档不同，已停止重置以保护原存档')
    return path
  end
  local f=assert(io.open(path..'.tmp','wb'),'无法创建重置前备份')
  assert(f:write(raw),'重置前备份写入失败')
  assert(f:flush(),'重置前备份刷新失败');assert(f:close(),'重置前备份关闭失败')
  assert(os.rename(path..'.tmp',path),'重置前备份提交失败')
  assert(read(path)==raw,'重置前备份核对失败')
  return path
end

function N.create(O,previous,now)
  require('restable/card_init');require('restable/card_level_desc')
  local initial=assert(card_init[0]);local level=assert(card_level_desc[1])
  local oldRole=previous and previous.role
  local role={gid=oldRole and oldRole.gid or {high=0,low=1},
    name='耄耋大帝',maxCardInstID=0,
    level=1,xp=0,leaderShip=level.Leadership,bagLimit=level.BagLimit,
    frdLimit=level.FrdLimit,storageLimit=card_cs_pb.STORAGE_LIMIT_INIT,
    tb=initial.Tb,by=initial.By,ap=initial.Ap,nextApTimer=0,
    credit=0,bp=0,vipLevel=0,accuTb=0,payFlag=0,vipAward=0}
  local state={version=1,roleProgressionVersion=require('offline/RoleProgression').version,
    starterProfileVersion=N.profileVersion,role=role,cards={},team={},cleared={},
    scores={},created=now,seed=31567,leader=2,
    introComplete=false,guideStep=0}
  -- Three starters are deployed; the original peach and scrolls go to the bag.
  for _,entry in ipairs(initial.Card)do
    if entry.ID~=0 and entry.IsInTeam==1 then
      local pos=#state.cards+1
      local id=require('offline/CardInstances').allocate(state)
      local card=O.card(entry.ID,entry.Level,id)
      local h=assert(card_hero_desc[entry.ID])
      -- Match the original card preview/evolution formula at the configured level.
      card.hp=math.floor(h.InitHP+entry.Level*h.HPGrow/1000)
      card.atk=math.floor(h.InitAtk+entry.Level*h.AtkGrow/1000)
      state.cards[pos]=card
      state.team[pos]={instID=id,arrayPos=pos,gid=role.gid}
    end
  end
  assert(#state.cards==3,'原配置中的三张新手卡数量不符')
  state.leader=state.cards[2].instID
  require('offline/StarterSupplies').apply(O,state)
  require('offline/CardInstances').migrate(state)
  require('offline/Inventory').migrate(state)
  require('offline/LoginRewards').refresh({state=state,testRewardTime=now})
  require('offline/Purchases').migrate(state)
  require('offline/Tasks').refresh(state,now)
  require('offline/Assemble').refresh(state)
  require('offline/Sweeps').refresh({state=state,testSweepTime=now})
  require('offline/CardDecompose').refresh({state=state})
  require('offline/GoldExchange').refresh({state=state,testTaskTime=now})
  return state
end

function N.apply(O,source)
  if not N.requestID then return false end
  assert(N.requestID:match('^[a-zA-Z0-9_-]+$'),'重置标识无效')
  local old=O.state
  if old and old.newGameReset and old.newGameReset.id==N.requestID then return false end
  local now=os.time();local state=N.create(O,old,now)
  -- Never replace a readable existing save unless its exact bytes are backed up.
  local saved=old and backup(O,source) or nil
  if old then assert(saved,'无法备份原存档，重置已停止')end
  state.newGameReset={id=N.requestID,at=now,backup=saved or ''}
  O.state=state
  local ok,err=pcall(O.save)
  if not ok then O.state=old;error(err)end
  O.log('new game reset committed '..N.requestID)
  return true
end

return N
