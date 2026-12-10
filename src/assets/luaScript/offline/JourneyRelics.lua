local R={}

R.catalog={
 furnace={name='八卦炉', benefit='营地锻炼额外升 1 级', cost='营地休息少回 20% 生命'},
 dodge_c_foehp10={name='招妖轮', benefit='全队闪避 +15%', cost='敌方生命 +10%'},
 crit_relics={name='百宝铃', benefit='每持有一件仙宝，全队暴击 +6%', cost='营地休息少回 20% 生命'},
 purse={name='金元宝匣', benefit='出发获得 80 金币', cost='第一个商店价格翻倍'},
 dmg_c_foehp10={name='招妖镜', benefit='全队物伤、法伤 +15%', cost='敌方生命 +10%'},
 foehp_elite={name='伏魔索', benefit='精英敌方生命 −24%', cost='战斗经验 −25%'},
 fourth={name='多宝阁', benefit='战斗奖励多一项可选', cost='战斗金币 −30%'},
 res_streak={name='常胜甲', benefit='每连赢一场，全队物抗、法抗 +4%，最多六场', cost='战斗胜利后不回复生命'},
 ten_back={name='流云针', benefit='后排卡牌韧性 +43%', cost='背包容量 −3'},
}
local starters={
 {'furnace','dodge_c_foehp10','crit_relics'},
 {'purse','dmg_c_foehp10','foehp_elite'},
}
local battlePool={'fourth','res_streak','ten_back','furnace','crit_relics',
 'foehp_elite','dmg_c_foehp10','dodge_c_foehp10'}

function R.has(run,key)
 for _,held in ipairs(run.relics or {})do
  if held==key then return true end
 end
 return false
end

function R.offer(run,source)
 if source=='start' then
  local batch=starters[1+run.seed%#starters]
  return {batch[1],batch[2],batch[3]}
 end
 local result={}
 local offset=(run.seed+run.wins-1)%#battlePool
 for i=1,#battlePool do
  local key=battlePool[(offset+i-1)%#battlePool+1]
  if not R.has(run,key) then result[#result+1]=key end
  if #result>=3 then break end
 end
 return result
end

function R.take(run,key)
 for _,offered in ipairs(run.relicOffer)do
  if offered==key then
   assert(not R.has(run,key),'该仙宝已经持有')
   run.relics[#run.relics+1]=key
   if key=='purse' then run.gold=run.gold+80 end
   return
  end
 end
 error('这个仙宝不在当前选项中',0)
end

function R.combat(run)
 local rules={stats={},foeHp=100,eliteHp=100,backTenacity=0,rest=400,training=2,
  winXp=4,winGold=100,winHeal=200,lootCount=3}
 for _,key in ipairs(run.relics or {})do
  if key=='furnace' then
   rules.training=rules.training+1;rules.rest=rules.rest-200
  elseif key=='dodge_c_foehp10' then
   rules.stats.dodgePct=15;rules.foeHp=rules.foeHp+10
  elseif key=='crit_relics' then
   rules.stats.critPct=6*#run.relics;rules.rest=rules.rest-200
  elseif key=='dmg_c_foehp10' then
   rules.stats.physicalDamagePct=15;rules.stats.magicDamagePct=15;rules.foeHp=rules.foeHp+10
  elseif key=='foehp_elite' then
   rules.eliteHp=76;rules.winXp=3
  elseif key=='fourth' then
   rules.lootCount=4;rules.winGold=70
  elseif key=='res_streak' then
   local resistance=4*math.min(run.streak or 0,6)
   rules.stats.physicalResistPct=resistance;rules.stats.magicResistPct=resistance;rules.winHeal=0
  elseif key=='ten_back' then
   rules.backTenacity=43
  end
 end
 return rules
end

function R.shopPrice(run,price)
 return R.has(run,'purse') and run.shopVisits==1 and price*2 or price
end

return R
