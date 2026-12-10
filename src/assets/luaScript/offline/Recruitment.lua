-- User-selected offline quality odds, not an official server probability.
local R={purplePercent=15}
function R.pools(desc)
  local pools={purple={},other={}}
  for id,h in pairs(desc)do
    -- Only real hero-series cards; enemy variants can be mislabeled Type 1.
    if math.floor(id/1000000)==21 and h.Type==1 and h.Star>=3 and h.Star<=5
      and not(h.Star==4 and id%1000==130) and h.StrenLevel==0 and h.AvatarID~=0 and h.InitHP>1 and h.InitAtk>1 then
      local pool=h.Star==5 and pools.purple or pools.other
      pool[#pool+1]=id
    end
  end
  table.sort(pools.purple);table.sort(pools.other)
  assert(#pools.purple>0 and #pools.other>0,'普通招募品质卡池缺失')
  return pools
end
-- Premium boxes share ordinary hero odds. Bodhi is the Moon Box's four-letter reward.
function R.heroPools(desc)
  local source=R.pools(desc);local result={purple={},other={}}
  for kind,list in pairs(source)do
    for _,id in ipairs(list)do if id~=21500309 then result[kind][#result[kind]+1]=id end end
  end
  assert(#result.purple>0 and #result.other>0,'高级英雄奖池缺失')
  return result
end
function R.choose(O,pools)
  local pool=O.rand(100)<=R.purplePercent and pools.purple or pools.other
  return pool[O.rand(#pool)]
end
return R
