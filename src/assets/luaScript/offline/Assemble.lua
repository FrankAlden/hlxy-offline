local TrustWork=require('offline/TrustWork')
-- Permanent collection, using the APK's four independent 64-bit bitmaps.
-- MAX enums mean the configured full evolution stage (the original help says
-- 满阶), not any lower-stage card merely reaching its current MaxLevel.
local A={version=1}
require('restable/card_hero_desc')
require('restable/card_assemble_desc')

local function ledger(state)
  local changed=false
  if not state.assembleCollection then
    state.assembleCollection={version=A.version,types={}}
    changed=true
  end
  local l=state.assembleCollection
  assert(l.version==A.version and type(l.types)=='table','组合收集存档版本无效')
  for t=1,4 do
    local key=tostring(t)
    if not l.types[key] then l.types[key]={low=0,high=0};changed=true end
    for _,word in ipairs({'low','high'})do
      local n=l.types[key][word]
      assert(type(n)=='number' and n>=0 and n<4294967296 and n==math.floor(n),
        '组合收集位图无效')
    end
  end
  return l,changed
end

local function mask(state,t)
  local l=state and state.assembleCollection
  return l and l.types[tostring(t)] or {low=0,high=0}
end

local function bit(pos)
  assert(pos>=1 and pos<=64 and pos==math.floor(pos),'组合卡牌位置无效')
  return pos<=32 and 'low' or 'high',2^((pos-1)%32)
end

function A.has(state,t,pos)
  local word,value=bit(pos)
  return math.floor(mask(state,t)[word]/value)%2==1
end

-- Shared by initial grants, drops, recruitment, all rewards, upgrades/evolution,
-- and future grant handlers. Call before saving; never reconstruct lost cards.
function A.record(state,card)
  local h=assert(card_hero_desc[card.resID],'组合收集缺少卡牌配置')
  local t=h.AssembleType
  if t==0 then return false end
  assert(t>=1 and t<=4,'组合卡牌类型无效')
  local l=ledger(state);local word,value=bit(h.AssemblePos)
  local m=l.types[tostring(t)]
  if math.floor(m[word]/value)%2==1 then return false end
  m[word]=m[word]+value
  return true
end

function A.refresh(state)
  -- Validate the eight ledger words once in this uninterrupted logical pass;
  -- each card config, category and bit position remains individually checked.
  local l,changed=ledger(state)
  for _,cards in ipairs({state.cards,state.warehouse or {}})do
    for _,card in ipairs(cards)do
      TrustWork.check('collection')
      local h=assert(card_hero_desc[card.resID],'组合收集缺少卡牌配置')
      local t=h.AssembleType
      if t~=0 then
        assert(t>=1 and t<=4,'组合卡牌类型无效')
        local word,value=bit(h.AssemblePos);local m=l.types[tostring(t)]
        if math.floor(m[word]/value)%2~=1 then m[word]=m[word]+value;changed=true end
      end
    end
  end
  return changed
end

function A.complete(state,desc)
  local any=false
  for _,id in ipairs(desc.Cards)do
    if id~=0 then
      any=true
      local h=assert(card_hero_desc[id],'组合材料配置不存在')
      assert(h.AssembleType==desc.Type,'组合材料类型与组合表不一致')
      if not A.has(state,desc.Type,h.AssemblePos)then return false end
    end
  end
  return any
end

local totals=setmetatable({},{__mode='k'})
-- Static original rows are session immutable. Development hot reload must
-- invalidate this projection before publishing changed rows. Ledger edits are
-- always content-checked through all eight bitmap words; return values detached.
function A.invalidateTotals(state)if state then totals[state]=nil else totals=setmetatable({},{__mode='k'})end end
function A.total(state)
  local key={card_assemble_desc}
  for i=1,4 do local m=mask(state,i);key[#key+1]=m.low;key[#key+1]=m.high end
  local old=totals[state];local match=old~=nil
  if old then for i,v in ipairs(key)do if old.key[i]~=v then match=false;break end end end
  if match then return {hp=old.hp,atk=old.atk,count=old.count}end
  local hp,atk,count=0,0,0
  for _,desc in ipairs(card_assemble_desc)do
    if A.complete(state,desc)then hp=hp+desc.Hp;atk=atk+desc.Atk;count=count+1 end
  end
  totals[state]={key=key,hp=hp,atk=atk,count=count}
  return {hp=hp,atk=atk,count=count}
end

function A.entry(state,t)
  local m=mask(state,t)
  return {type=t,value={low=m.low,high=m.high}}
end

function A.login(state)
  local list={}
  for t=1,4 do list[#list+1]=A.entry(state,t)end
  return {AssembleList=list}
end

function A.messages(O,before,after,req)
  -- Login already carries all four words. Updates replace a whole type rather
  -- than OR-ing deltas in the client, so repeated delivery cannot add stats.
  if req.msg2s.type==card_cs_pb.LOGIN then return {} end
  local out={}
  for t=1,4 do
    local a,b=mask(before,t),mask(after,t)
    if a.low~=b.low or a.high~=b.high then
      out[#out+1]=O.response(card_cs_pb.MISC,'cardMisc',
        {cmd=card_cs_pb.ASSEMBLE_NOTIFY,assemble=A.entry(after,t)})
    end
  end
  return out
end

return A
