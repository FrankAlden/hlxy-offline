-- Pure previews and transactional CardScore grants shared by manual/Sweep awards.
-- Low tiers (SetID in rules.lowTierFullEquip) drop full equipment x1; higher tiers
-- roll fragmentPercent% fragment x3 else full equipment x1. Call grant inside
-- FeatureEconomy/Tasks: it deliberately does not save or emit.
local G={version=1}
local C=require('offline/HavocEquipmentCatalog')
local R=require('offline/HavocEquipmentRules')
local E=require('offline/FeatureEconomy')
local nodes
local function nodeConfig(map,node)
  if not nodes then
    require('restable/card_havoc_desc');nodes={}
    for _,d in pairs(card_havoc_desc)do
      nodes[d.MapID]=nodes[d.MapID]or {};assert(not nodes[d.MapID][d.NodeID],'重复天宫节点配置')
      nodes[d.MapID][d.NodeID]=d
    end
  end
  assert(type(map)=='number'and map%1==0 and type(node)=='number'and node%1==0 and node>=2 and node%2==0,'宝箱节点无效')
  return assert(nodes[map]and nodes[map][node/2],'天宫宝箱配置不存在')
end
-- Per-map preview: for each weighted tier, list equipment pieces and (high tiers) fragments,
-- each with its per-box box probability. Low tiers: tierWeight%. High tiers: fragment
-- piece = tierWeight * fragmentPercent/100 / #frag; equipment piece = tierWeight * (100-fp)/100 / #equip.
function G.preview(map)
  local multiplier=require('offline/HavocRules').rewardMultiplier
  local tiers=R.tiers(map);local out={map=map,name=C.mapName(map),policy=R.version,supported=R.weights[map]~=nil,tiers={},items={}}
  for _,tier in ipairs(tiers)do
    local w=R.weights[map][tier];local low=R.lowTierFullEquip[tier]
    local group={tier=tier,weight=w,items={}}
    local eqp=C.equipment(tier);local frag=C.fragments(tier)
    if low then
      for _,id in ipairs(eqp)do
        local item={id=id,name=card_scoredesc[id].Name,kind='equipment',count=R.quantity.equipment*multiplier,tier=tier,
          chance=w/#eqp}
        group.items[#group.items+1]=item;out.items[#out.items+1]=item
      end
    else
      -- fragments
      local fragChance=w*R.fragmentPercent/100/#frag
      for _,id in ipairs(frag)do
        local item={id=id,name=card_scoredesc[id].Name,kind='fragment',count=R.quantity.fragment*multiplier,tier=tier,chance=fragChance}
        group.items[#group.items+1]=item;out.items[#out.items+1]=item
      end
      -- equipment
      local eqChance=w*(100-R.fragmentPercent)/100/#eqp
      for _,id in ipairs(eqp)do
        local item={id=id,name=card_scoredesc[id].Name,kind='equipment',count=R.quantity.equipment*multiplier,tier=tier,chance=eqChance}
        group.items[#group.items+1]=item;out.items[#out.items+1]=item
      end
    end
    out.tiers[#out.tiers+1]=group
  end
  return out
end
function G.grant(O,map,node,operation)
  nodeConfig(map,node)
  local h=assert(O.state.havocOffline,'缺少大闹天宫挑战记录')
  assert(E.uint(h.round)and h.round>0 and type(h.claims)=='table'and type(h.wins)=='table','大闹天宫领取记录无效')
  local current=map..':'..node
  assert(h.wins[map..':'..(node-1)]and not h.claims[current],'此节点尚未攻克或奖励已领取')
  assert(operation and E.uint(operation.serial)and operation.serial>0,'装备奖励操作编号无效')
  -- Source-ambiguous maps preserve all base awards, and never create a new pool.
  if not R.weights[map]then return {} end
  local ledger=O.state.havocEquipment
  if not ledger then
    ledger={version=G.version,policy=R.version,seed=R.seed(h.equipmentSeedAnchor or h.started),draws=0,receipts={}}
    O.state.havocEquipment=ledger
  end
  assert(ledger.version==G.version and ledger.policy==R.version and E.uint(ledger.draws)
    and type(ledger.receipts)=='table','装备奖励存档版本或记录无效')
  local key=h.round..':'..map..':'..node
  assert(not ledger.receipts[key],'此轮装备奖励已领取，不能重复发放')
  local reward,nextSeed,steps=R.draw(ledger.seed,map)
  assert(E.uint(ledger.draws+steps),'装备随机计数超出存档范围')
  -- Type 4 equipment and ArmType 7 fragments both use the original Score account.
  local d=assert(card_scoredesc[reward.id]);assert(d.Type==4 and(d.ArmType==7)==(reward.kind=='fragment'),'装备原分类不一致')
  local quantity=reward.quantity*require('offline/HavocRules').rewardMultiplier
  E.score(O.state,reward.id,quantity)
  ledger.receipts[key]={round=h.round,map=map,node=node,serial=operation.serial,id=reward.id,value=quantity,
    kind=reward.kind,tier=reward.tier or 0,policy=R.version,seedBefore=ledger.seed,seedAfter=nextSeed,steps=steps}
  ledger.seed=nextSeed;ledger.draws=ledger.draws+steps
  return {{type=card_cs_pb.AWARD_SCORE,id=reward.id,value=quantity}}
end
return G
