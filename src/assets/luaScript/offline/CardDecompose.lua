-- Recipes and eligibility are from card_decompose and the original two UIs.
-- All mutations run inside Tasks.install's deferred-save transaction.
local D={version=1,scoreID=63000001}
local T=require('offline/Tasks')
local Inventory=require('offline/Inventory')
local Instances=require('offline/CardInstances')
require('restable/card_decompose');require('restable/card_scoredesc')
local God=require('offline/GodDecompose')
local replies=setmetatable({},{__mode='k'})
local delivered={}
local loginSerial=0
local function uint(n)return type(n)=='number' and n>=0 and n%1==0 and n<=4294967295 end
function D.refresh(O)
  if O.state.decomposition==nil then O.state.decomposition={version=D.version,lastSerial=0};return true end
  assert(O.state.decomposition.version==D.version and uint(O.state.decomposition.lastSerial),'碎卡记录版本无效')
  return false
end
function D.onLogin(O)
  loginSerial=O.state.decomposition.lastSerial
  local last=O.state.decomposition.last
  if last then delivered[last.cardInstID]=true end
end
function D.matches(id,condition)
  local s=tostring(id)
  return id==condition or (s:sub(1,3)=='216' and s:sub(-3)==tostring(condition):sub(-3))
end
local function guard(owner,name,id)
  if owner and type(owner[name])=='function' then
    -- Do not silently permit consumption if a client lock/team query fails.
    return owner[name](owner,id)==true
  end
  return false
end
function D.allowed(h)
 if not h then return false end
 if God.handles(h)then return true end
 if h.Type==require('offline/CardKinds').types.Exp then return h.ID==24500402 or h.ID==24600404 end
 return (h.Type==1 or h.Type==2)and h.Star==5 and math.floor(h.ID/1000000)~=26
end
function D.context(O)
 local ctx={index=Inventory.index(O.state),counts={},conditions={},removed={}}
 for _,e in pairs(ctx.index)do local id=e.card.resID;ctx.counts[id]=(ctx.counts[id]or 0)+1 end
 return ctx
end
function D.advance(ctx,plan)
 local id=plan.card.resID;ctx.counts[id]=ctx.counts[id]-1
 ctx.index[plan.card.instID]=nil;ctx.removed[plan.card.instID]=true
 for _,out in ipairs(plan.recipe.CardList)do if out.NewID~=0 then ctx.counts[out.NewID]=(ctx.counts[out.NewID]or 0)+out.NewNum end end
 ctx.conditions={}
end
function D.plan(O,q,ctx)
  local kind=q.decomposeType;local id=q.cardInstID
  assert(kind==1 or kind==2,'碎卡/分解类型无效')
  assert(uint(id) and id>0,'卡牌实例无效')
  local entry=assert((ctx and ctx.index or Inventory.index(O.state))[id],'目标卡不在背包或仓库中')
  local card=entry.card
  if kind==1 then assert(D.allowed(card_hero_desc[card.resID]),'仅紫卡、金边紫卡、指定神卡、九千年蟠桃和蟠桃王可拆解')end
  local d=assert(card_decompose[kind*10000000+card.resID],'此卡没有对应的碎卡/分解配方')
  assert(d.CardID==card.resID,'配方与目标卡不匹配')
  if kind==2 then
    local s=tostring(card.resID)
    assert(s:sub(2,2)=='1' and s:sub(1,3)~='216','原碎卡入口不允许此类卡牌')
  end
  for _,m in ipairs(O.state.team)do assert(m.instID~=id,'上阵卡不能碎卡或分解')end
  assert(O.state.leader~=id,'队长不能碎卡或分解')
  assert(not O.isCardLocked(id) and not guard(CardLogic,'isLocked',id),'锁定卡不能碎卡或分解')
  assert(not O.isCardInOtherTeam(id) and not guard(TeamSystem,'IsInTeam',id)
    and not guard(TeamManager,'IsInPVPDefTeam',id)
    and not guard(TeamManager,'IsInWorldPVPDefTeam',id),'其他队伍中的卡不能碎卡或分解')
  for _,field in ipairs({'CostTB','CostBy','ScoreNum','CondID','CondNum'})do
    assert(uint(d[field]),'碎卡配方字段未确认: '..field)
  end
  if d.CondID~=0 then
    assert(card_hero_desc[d.CondID],'条件卡配置不存在')
    local count=0
    if ctx then
      local total=ctx.conditions[d.CondID]
      if total==nil then total=0;for res,n in pairs(ctx.counts)do if D.matches(res,d.CondID)then total=total+n end end;ctx.conditions[d.CondID]=total end
      count=total-(D.matches(card.resID,d.CondID)and 1 or 0)
    else
      for _,location in ipairs({'cards','warehouse'})do for _,c in ipairs(O.state[location])do
        if c.instID~=id and D.matches(c.resID,d.CondID)then count=count+1 end
      end end
    end
    -- CondID/CondNum are cards which must REMAIN owned, not extra materials.
    assert(count>=d.CondNum,'条件卡数量不足，必须保留原配方要求的卡牌数量')
  else assert(d.CondNum==0,'无条件卡但配方要求数量，暂不支持')end
  assert(O.state.role.tb>=d.CostTB,'钻石不足')
  assert(O.state.role.by>=d.CostBy,'金币不足')
  assert(card_scoredesc[D.scoreID],'万能碎片配置缺失')
  for _,out in ipairs(d.CardList)do
    assert(uint(out.NewID) and uint(out.NewNum),'返卡配方无效')
    if out.NewID~=0 then
      assert(card_hero_desc[out.NewID] and out.NewNum>0,'返还卡牌配置不存在')
    else assert(out.NewNum==0,'无卡牌 ID 的返卡数量尚未确认')end
  end
  return {recipe=d,card=card,location=entry.location,kind=kind}
end
local function response(O,receipt)
  local msg=O.response(card_cs_pb.DECOMPOSE,'decompose',{
    err=0,cardInstID=receipt.cardInstID,list=receipt.list})
  -- S2CCardDecompose has no type/source. Preserve them on its local envelope,
  -- as O.flush passes this exact protobuf object to both registered listeners.
  replies[msg]=receipt;return msg
end
function D.execute(O,q,batch,ctx)
  local last=O.state.decomposition.last
  if last and last.cardInstID==q.cardInstID then
    assert(last.kind==q.decomposeType,'重复碎卡请求的类型不一致')
    O.emit(response(O,last));return
  end
  local plan=D.plan(O,q,ctx);local d=plan.recipe;local state=O.state
  state.role.tb=state.role.tb-d.CostTB;state.role.by=state.role.by-d.CostBy
  if ctx then D.advance(ctx,plan)else
    local kept={}
    for _,c in ipairs(state[plan.location])do if c.instID~=q.cardInstID then kept[#kept+1]=c end end
    state[plan.location]=kept
  end
  local serial=state.decomposition.lastSerial+1;assert(uint(serial),'碎卡操作编号超出范围')
  local receipt={serial=serial,cardInstID=q.cardInstID,kind=plan.kind,source=plan.location,
    resID=plan.card.resID,list={},batch=batch}
  for _,out in ipairs(d.CardList)do if out.NewID~=0 then
    for n=1,out.NewNum do
      -- Fragment UI says level-one normal cards. CardObject(false) initializes
      -- InitHP/InitAtk, no learned leader skill, empty skill list and ulti lv 1.
      local c=O.card(out.NewID,1,Instances.allocate(state))
      c.leaderSkillID=0;c.skillList={};c.activeSkillPos=0;c.ultiSkillLv=1;c.xp=0
      state.cards[#state.cards+1]=c;receipt.list[#receipt.list+1]=T.clone(c)
    end
  end end
  local key=tostring(D.scoreID)
  local score=(state.scores[key] or 0)+d.ScoreNum
  assert(uint(score),'万能碎片数量超出原协议范围')
  if d.ScoreNum>0 then state.scores[key]=score end
  state.decomposition.last=receipt
  state.decomposition.lastSerial=serial
  -- The original callbacks own deletion/insertion. Do not pre-delete via REMOVE
  -- or insert rewards twice via INSERT before their DECOMPOSE acknowledgement.
  local messages={response(O,receipt)}
  if (not batch and d.ScoreNum>0)or(batch and batch.last and batch.score>0)then messages[#messages+1]=O.response(card_cs_pb.SCORE_CHG,'cardChg',{
    scoreID=D.scoreID,scoreValue=score})end
  if not batch or batch.last then
    for _,m in ipairs(O.propertyMessages(state.role))do messages[#messages+1]=m end
  end
  if not ctx then O.save()end -- bulk saves once after compacting the bag
  for _,m in ipairs(messages)do O.emit(m)end
end
function D.accept(msg,kind)
  if msg.eno~=0 or msg.msg2c.decompose.err~=0 then return nil end
  local receipt=replies[msg]
  if not receipt or receipt.kind~=kind or receipt.serial<=loginSerial or delivered[receipt.cardInstID]then return nil end
  delivered[receipt.cardInstID]=true;return receipt
end
function D.removeClient(msg)
  local receipt=assert(replies[msg]);local id=receipt.cardInstID
  if receipt.source=='warehouse' then storelogic:delCard(id)else CardLogic:DelCard(id)end
  if (not receipt.batch or receipt.batch.last)and CardLayer and CardLayer.storeLayer and heroStore then
    heroStore:updatePageCount();heroStore:removeList(false)
    heroStore:createStoreList(heroStore.turnPage.iCurrPage);heroStore:UpdatePageUI()
  end
end
return D
