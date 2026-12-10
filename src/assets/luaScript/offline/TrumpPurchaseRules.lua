-- User-confirmed v31 offline rewards. Prices/04:00/three slots are original;
-- quantities, shelf sampling and inventory-weighted draws are offline policy.
local R={version=1,basePerPurchase=1,giftPerPurchase=1,rulaiGiftMultiplier=100,initialStockPerSlot=10,
  hotspotCount=3,maxBatch=10,unlockLevel=60,refreshHour=4,
  selection='uniform_distinct_source_confirmed_essences',
  drawPolicy='uniform_remaining_inventory_unit',repeatAcrossRounds=true,pity=false,
  paidRefreshLimit=false,modulus=2147483647,seedSalt=310019}
function R.period(now)return math.floor((now+28800-R.refreshHour*3600)/86400)end
function R.next(seed,n)
  assert(type(seed)=='number'and seed%1==0 and seed>0 and seed<R.modulus,'热点随机状态无效')
  assert(type(n)=='number'and n%1==0 and n>0 and n<R.modulus,'热点抽样范围无效')
  local limit=math.floor((R.modulus-1)/n)*n;local steps,value=0
  repeat seed=seed*48271%R.modulus;value=seed-1;steps=steps+1 until value<limit
  return seed,value%n+1,steps
end
function R.seed(role)
  -- Stable account identity gives the first failed query the same retry result.
  -- Thereafter only this feature advances its saved stream; no global RNG calls.
  local g=role.gid or {};local text=tostring(g.high or 0)..':'..tostring(g.low or 0)
  local seed=R.seedSalt
  for i=1,#text do seed=(seed*131+text:byte(i))%(R.modulus-1)end
  return seed+1
end
return R
