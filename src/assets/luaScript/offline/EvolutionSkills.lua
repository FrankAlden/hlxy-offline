-- All legal evolutions preserve trained ultimate level; never change original caps.
local E={}
local bindings=setmetatable({},{__mode='k'})
local issued=0
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
local function fingerprint(q)
  local ids={};for _,v in ipairs(q.consumeCardIDs)do ids[#ids+1]=v.instID end
  table.sort(ids);return tostring(q.targetCard.instID)..'/'..table.concat(ids,':')
end
-- The original offline transport delivers this protobuf object in process.
-- Its binding is outside protobuf fields; a reconstructed envelope must retain
-- serial + expected form, exactly as other existing offline request envelopes do.
function E.attach(O,q,serial,expectedResID)
  if bindings[q]then return bindings[q]end
  local ledger=O.state and O.state.cardEvolutions
  assert(not ledger or(ledger.version==1 and uint(ledger.serial)),'进化操作记录无效')
  if not serial then issued=math.max(issued,ledger and ledger.serial or 0)+1;serial=issued end
  assert(uint(serial)and serial>0,'进化操作编号无效')
  local card=not expectedResID and O.find(q.targetCard.instID)
  local b={serial=serial,resID=expectedResID or(card and card.resID),key=fingerprint(q)}
  bindings[q]=b;return b
end
function E.prepare(O,q,card)
  -- Reuse the already validated planner target, without another inventory scan.
  local b=E.attach(O,q,nil,card.resID)
  local ledger=O.state.cardEvolutions
  assert(not ledger or b.serial>ledger.serial,'此进化请求已处理或过期，请重新选择')
  assert(b.key==fingerprint(q)and b.resID==card.resID,'卡牌形态或进化材料已变化，请重新选择')
  return b
end
function E.commit(O,b,plan)
  O.state.cardEvolutions={version=1,serial=b.serial,last={key=b.key,target=plan.target.instID,
    oldResID=plan.target.resID,newResID=plan.nextCard.resID,before=plan.target.ultiSkillLv,after=plan.nextCard.ultiSkillLv}}
end
function E.normalForInfo(state,resID)
  local h=assert(card_hero_desc[resID])
  if not state then return h.NormalSkillID end
  local P=require('offline/FofaProfiles')
  return P.normal(P.snapshot(state,{resID=resID,instID=0}),h)
end
function E.inherit(oldDesc,nextDesc,level)
  assert(type(level)=='number'and level%1==0 and level>=1 and level<=oldDesc.MaxUltiSkillLevel,
    '进化前必杀技等级超出原配置上限')
  assert(level<=nextDesc.MaxUltiSkillLevel,string.format(
    '进化技能上限冲突：%s → %s，现有技能%d级，目标上限%d级',
    tostring(oldDesc.ID),tostring(nextDesc.ID),level,nextDesc.MaxUltiSkillLevel))
  return level
end
-- Delayed replies cannot rewind a later evolution, training or aura operation.
function E.accept(O,msg)
  if msg.eno~=0 then return true end
  local c=msg.msg2c.upclass.card
  local current=O.find(c.instID);if not current then return false end
  for _,k in ipairs({'resID','level','xp','hp','atk','ultiSkillLv','leaderSkillID','activeSkillPos'})do
    if current[k]~=c[k]then return false end
  end
  if #(current.skillList or{})~=#c.skillList then return false end
  for i,v in ipairs(current.skillList or{})do if c.skillList[i]~=v then return false end end
  return true
end
return E
