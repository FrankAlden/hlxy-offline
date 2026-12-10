-- Offline user-approved parameters; NOT official drop probabilities.
-- Tier names map to original SetID. Low tiers (SetID in lowTierFullEquip) always drop full
-- equipment x1; higher tiers roll fragmentPercent% fragment x3 else full equipment x1.
local R={version=1,quantity={equipment=1,fragment=3},fragmentPercent=95,lowTierFullEquip={1,2},
  weights={[1]={[1]=60,[2]=40},[2]={[2]=30,[3]=70},[3]={[3]=20,[4]=50,[5]=30},[4]={[4]=20,[5]=40,[6]=40},[5]={[5]=20,[6]=80},[6]={[6]=50,[7]=50},[7]={[6]=30,[7]=70},[8]={[7]=80,[8]=20},[9]={[7]=40,[8]=60},[10]={[7]=20,[8]=80}},nodeWeight=false,pity=false,selection='tier_then_piece_then_equip_or_fragment',
  seedPolicy='persisted_havoc_started_independent_stream',legacySeedAnchor=0,modulus=2147483647}
local C=require('offline/HavocEquipmentCatalog')
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end
function R.seed(started)
  assert(uint(started),'缺少可靠的大闹天宫时间记录，不能生成装备奖励')
  return (started%(R.modulus-1)+130363)%(R.modulus-1)+1
end
function R.next(seed,n)
  assert(uint(seed)and seed>0 and seed<R.modulus,'装备奖励随机状态无效')
  assert(uint(n)and n>0 and n<R.modulus,'装备奖励抽样范围无效')
  local limit=math.floor((R.modulus-1)/n)*n;local steps=0;local value
  repeat seed=seed*48271%R.modulus;value=seed-1;steps=steps+1 until value<limit
  return seed,value%n+1,steps
end
function R.tiers(map)
  local weights=R.weights[map];if not weights then return {} end
  local ids,total={},0
  for id,weight in pairs(weights)do
    assert(uint(id)and id>0 and uint(weight)and weight>0,'装备奖励档次参数无效')
    assert(#C.equipment(id)>0,'此档次缺少合法装备候选')
    ids[#ids+1]=id;total=total+weight
  end
  assert(total==100,'装备奖励档次概率合计必须为100%');table.sort(ids);return ids
end
function R.draw(seed,map)
  local tiers=R.tiers(map);assert(#tiers>0,'此地图尚无可确认的装备来源')
  local nextSeed,roll,steps=R.next(seed,100);local tier,cumulative
  cumulative=0
  for _,id in ipairs(tiers)do cumulative=cumulative+R.weights[map][id];if roll<=cumulative then tier=id;break end end
  assert(tier,'装备奖励档次抽样失败')
  local low=R.lowTierFullEquip[tier]
  local row
  if low then
    local eqPool=C.equipment(tier)
    nextSeed,index,extra=R.next(nextSeed,#eqPool);steps=steps+extra
    row={id=eqPool[index],quantity=R.quantity.equipment,kind='equipment',tier=tier}
  else
    -- 95% fragment x3 / 5% full equipment x1
    local fragPool=C.fragments(tier);local eqPool=C.equipment(tier)
    assert(#fragPool>0 and #eqPool>0,'高档缺少成品/碎片候选')
    nextSeed,fr,extra=R.next(nextSeed,100);steps=steps+extra
    if fr<=R.fragmentPercent then
      nextSeed,index,extra=R.next(nextSeed,#fragPool);steps=steps+extra
      row={id=fragPool[index],quantity=R.quantity.fragment,kind='fragment',tier=tier}
    else
      nextSeed,index,extra=R.next(nextSeed,#eqPool);steps=steps+extra
      row={id=eqPool[index],quantity=R.quantity.equipment,kind='equipment',tier=tier}
    end
  end
  return row,nextSeed,steps
end
return R
