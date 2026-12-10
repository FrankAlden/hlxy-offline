local I={}
local Relics=require('offline/JourneyRelics')
I.items={
 peach={name='仙桃',text='回复一张卡 50% 生命',sell=10,price=20,heal=500},
 revive={name='还魂丹',text='复活一张卡并恢复 40% 生命',sell=37,price=75,revive=true},
 ginseng={name='人参果',text='全队存活卡牌回复 50% 生命',sell=37,price=75,teamHeal=500},
 exp1={name='经验丹·小',text='一张卡升 1 级',sell=10,price=20,growth=1},
 exp3={name='经验丹·中',text='一张卡升 3 级',sell=20,price=40,growth=3},
 exp8={name='经验丹·大',text='一张卡升 8 级',sell=65,price=130,growth=8},
 wash={name='洗髓丹',text='重抽一张卡的一项资质',sell=20,price=40,wash=true},
 evo2={name='绿色进化石',text='白卡进化为绿卡',sell=20,price=40,tier=2},
 evo3={name='蓝色进化石',text='绿卡进化为蓝卡',sell=37,price=75,tier=3},
 evo4={name='紫色进化石',text='蓝卡进化为紫卡',sell=65,price=130,tier=4},
 evo5={name='金色进化石',text='紫卡进化为金卡',sell=65,price=130,tier=5},
 evo6={name='橙色进化石',text='金卡进化为橙卡',sell=110,price=220,tier=6},
}

function I.limit(run)
 return Relics.has(run,'ten_back') and 9 or 12
end

function I.add(run,key)
 assert(I.items[key],'未知旅程道具')
 run.bag=run.bag or {}
 assert(#run.bag<I.limit(run),'旅程背包已满')
 run.bag[#run.bag+1]=key
end

function I.heal(card,amount)
 if card.hp>0 then card.hp=math.min(1000,math.max(1,card.hp+amount)) end
end

function I.targetError(card,item)
 if item.teamHeal then return end
 if not card then return '请选择一张卡牌' end
 if item.revive then
  if card.hp~=0 then return '还魂丹只能用于阵亡卡牌' end
 elseif card.hp<=0 then
  return '请选择存活卡牌'
 elseif item.tier then
  local h=card_hero_desc[card.resID]
  local nextID=card.evolution or h.NextID
  local nextHero=card_hero_desc[nextID]
  if not nextHero or nextHero.Star~=item.tier or h.Star~=item.tier-1 then
   return '进化石品质不匹配'
  end
 end
end

function I.use(run,index,target,stat)
 local item=assert(I.items[(run.bag or {})[index]],'道具已不存在')
 local card=run.cards[target]
 local why=I.targetError(card,item)
 assert(not why,why)
 if item.teamHeal then
  for _,ally in ipairs(run.cards)do I.heal(ally,item.teamHeal)end
 elseif item.revive then card.hp=400
 elseif item.heal then I.heal(card,item.heal)
 elseif item.growth then card.growth=card.growth+item.growth
 elseif item.wash then
  assert(stat==1 or stat==2 or stat==3,'请选择一项资质')
  card.apt=card.apt or {3,3,3}
  run.itemRoll=(run.itemRoll or 0)+1
  card.apt[stat]=1+((run.seed+run.itemRoll*17+run.floor*13)%5)
 else
  card.resID=card.evolution or card_hero_desc[card.resID].NextID
  card.evolution=nil
  card.nextGrowth=card.growth+12
 end
 table.remove(run.bag,index)
end

return I
