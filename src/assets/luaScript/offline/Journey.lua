local J={daily=5,floors=15,names={'花果山','流沙河','火焰山','灵山'}}
local Tasks=require('offline/Tasks')
local Work=require('offline/TrustWork')
local Arena=require('offline/LocalArena')
local Treasures=require('offline/JourneyTreasures')
local Items=require('offline/JourneyItems')
local Events=require('offline/JourneyEvents')
local Relics=require('offline/JourneyRelics')
local chestItems={'peach','exp3','revive','ginseng','wash','exp8','evo2','evo3','evo4','evo5','evo6'}
local draft={23100106,23100114,23100115,23100116,23100117,23100118,23100120,23100121}
local evolution={21200302,21200400,21200100,21200404,21200120,21200200,21200403,21200301}
local scoreAwards={{65000002,30},{65040600,10},{67007006,3}}
local shopStock={{'evo2','evo3','exp1','exp3'},{'evo2','evo3','evo4','ginseng'},
 {'evo3','evo4','exp8','revive'},{'evo4','evo5','evo6','ginseng'}}
local rewards={{'peach','ginseng','exp1','exp3','wash','evo2','revive'},
 {'peach','exp3','exp8','evo2','evo3','revive','wash'},
 {'ginseng','exp3','exp8','evo3','evo4','revive','wash'},
 {'ginseng','exp8','evo4','evo5','evo6','revive','wash'}}
local planningPhases={route=true,ready=true,camp=true,shop=true}

local function today(O)
 local day=Tasks.day(Tasks.now(O))
 return day,math.floor((day+3)/7)
end

-- v215 chose positions implicitly by card index. Preserve existing assignments,
-- then place older cards and newly recruited cards into vacant positions.
local function formation(run)
 local used={}
 for _,card in ipairs(run.cards)do
  if card.slot then
   assert(card.slot%1==0 and card.slot>=1 and card.slot<=6 and not used[card.slot],
    '旅程站位无效')
   used[card.slot]=true
  end
 end
 for _,card in ipairs(run.cards)do
  if not card.slot then
   for slot=1,6 do
    if not used[slot] then card.slot=slot;used[slot]=true;break end
   end
   assert(card.slot,'旅程队伍超过六人')
  end
 end
end

function J.view(O)
 local day,week=today(O)
 local v=O.state.journey
 if not v then return {day=day,week=week,used=0,serial=0,mail={}} end
 local out=Tasks.clone(v)
 out.day=math.max(out.day,day)
 out.week=math.max(out.week,week)
 if out.day>v.day then out.used=0 end
 if out.run then formation(out.run) end
 return out
end

local function change(O,rev,fn)
 assert(not Work.busy() or Work.running(),'旅程正在结算，请稍候')
 local v=J.view(O)
 assert(rev==v.serial,'旅程记录已更新，请重试')
 v.serial=v.serial+1
 local result=fn(v,v.run)
 local old=O.state
 local candidate={}
 for k,x in pairs(old)do candidate[k]=x end
 candidate.journey=v
 O.state=candidate
 local ok,err=pcall(O.save,nil,old)
 if not ok then O.state=old;error(err,0)end
 return result
end

function J.start(O,rev)
 return change(O,rev,function(v,run)
  assert(not run or run.phase=='end','请先完成或放弃当前旅程')
  assert(v.used<J.daily,'今日次数已用完')
  v.used=v.used+1
  local pool={}
  for i=1,6 do pool[i]=1+(v.serial+i-2)%#draft end
  v.run={phase='draft',pool=pool,realm=1,floor=1,gold=30,wins=0,streak=0,
   cards={},bag={},relics={},seed=v.serial}
  return true
 end)
end

function J.draftName(i)
 return card_hero_desc[draft[i]].Name
end

function J.pick(O,rev,picks)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='draft' and #picks==3,'请选择三张白卡')
  local available={}
  for _,id in ipairs(run.pool)do available[id]=true end
  local slots={1,2,4}
  for index,id in ipairs(picks)do
   assert(available[id],'选卡重复或已失效')
   available[id]=nil
   run.cards[index]={resID=draft[id],evolution=evolution[id],growth=0,hp=1000,slot=slots[index]}
  end
  run.relics=run.relics or {}
  run.relicSource='start'
  run.relicOffer=Relics.offer(run,'start')
  run.phase='relic'
  return true
 end)
end

local function advance(run)
 if run.floor<J.floors then run.floor=run.floor+1
 else run.realm=run.realm+1;run.floor=1 end
 run.phase='route'
end

function J.options(run)
 if run.floor==J.floors then return {'boss'} end
 if run.floor%5==0 then return {'battle','camp'} end
 if run.floor%4==0 then return {'battle','chest'} end
 if run.floor%7==0 then return {'battle','shop'} end
 if run.floor%3==0 and Events.at(run) then return {'battle','event'} end
 return {'battle','elite'}
end

function J.canPlan(run)
 return planningPhases[run.phase]==true
end

function J.lineup(O,rev,selection)
 return change(O,rev,function(_,run)
  assert(run and J.canPlan(run),'当前阶段不能调整站位')
  local card=assert(run.cards[selection.index],'卡牌已不存在')
  local slot=selection.slot
  assert(type(slot)=='number' and slot%1==0 and slot>=1 and slot<=6,'站位无效')
  for _,other in ipairs(run.cards)do
   if other.slot==slot then other.slot=card.slot;break end
  end
  card.slot=slot
  return true
 end)
end

function J.enemies(run,kind)
 local depth=(run.realm-1)*J.floors+run.floor
 local strength=kind=='boss' and 1.35 or (kind=='elite' and 1.18 or 1)
 local rules=Relics.combat(run)
 local hpScale=rules.foeHp*(kind=='elite' and rules.eliteHp or 100)/10000
 local size=kind=='boss' and 3 or (run.realm>=3 and 3 or 2)
 local enemies={}
 for i=1,size do
  local id=draft[1+(run.seed+depth+i)%#draft]
  if kind=='boss' or run.realm>=3 then id=evolution[1+(run.seed+depth+i)%#evolution] end
  enemies[i]={resID=id,hp=math.floor((310+depth*35)*strength*hpScale),
   atk=math.floor((75+depth*4)*strength)}
 end
 return enemies
end

local function unit(O,id,slot,camp,hp,atk,ratio)
 local base=O.card(id,1,10000+camp*100+slot)
 local h=card_hero_desc[base.resID]
 return {instID=base.instID,camp=camp,pos=slot,resid=base.resID,base=base,
  hp=math.max(1,math.floor(hp*(ratio or 1000)/1000)),maxhp=hp,atk=atk,
  skill=h.NormalSkillID,ulti=h.UltiSkillID or 0,skillLevel=1,prof=h.Prof}
end

local function resolve(O,run,kind,serial,rules)
 local allies,enemies,cardsAt={},{},{}
 local modified=false
 for _,card in ipairs(run.cards)do
  if card.hp>0 then
   local apt=card.apt or {3,3,3}
   local ally=unit(O,card.resID,card.slot,0,950+card.growth*120+(apt[1]-3)*40+(apt[3]-3)*20,
    185+card.growth*29+(apt[2]-3)*12,card.hp)
   local stats=Tasks.clone(rules.stats)
   if card.slot>3 and rules.backTenacity>0 then stats.tenacityPct=rules.backTenacity end
   if next(stats) then ally.journeyStats=stats;modified=true end
   Treasures.apply(ally,card)
   allies[#allies+1]=ally
   cardsAt[card.slot]=card
  end
 end
 assert(#allies>0,'队伍已阵亡')
 for i,enemy in ipairs(J.enemies(run,kind))do
  enemies[i]=unit(O,enemy.resID,i,1,enemy.hp,enemy.atk)
 end
 local battle,won=Arena.battle(O,{journey=allies,journeyStats=modified,enemies=enemies},serial)
 for _,row in ipairs(battle.array.selfArray)do
  cardsAt[row.arrayPos].hp=math.max(0,math.ceil(row.lefthp*1000/row.maxhp))
 end
 return battle,won
end

function J.attachments()
 local p=card_cs_pb
 local out={{type=p.MAIL_ACC_TB,accID=0,Num=20000}}
 for _,row in ipairs(scoreAwards)do out[#out+1]={type=p.MAIL_ACC_SCORE,accID=row[1],Num=row[2]}end
 return out
end

local function grantFirstClear(O,v,run)
 if v.rewardWeek==v.week then return end
 v.rewardWeek=v.week
 v.mail[#v.mail+1]={idx=90000000+v.serial,title='重走西天路通关奖励',
  srcType=card_cs_pb.MAIL_SRC_SYS,sendTime=Tasks.now(O),readTime=0,fetchTime=0,acclist=J.attachments()}
 run.rewarded=true
end

local function nextReward(run)
 local flow=run.rewardFlow
 if flow then
  while #flow.treasures>0 do
   local kind=table.remove(flow.treasures,1)
   if #Treasures.options(run,kind)>0 then
    run.treasure=kind
    run.phase='treasure'
    return
   end
  end
  if flow.relic then
   local source=flow.relic
   local offer=Relics.offer(run,source)
   flow.relic=nil
   if #offer>0 then
    run.relicOffer=offer
    run.relicSource=source
    run.phase='relic'
    return
   end
  end
  run.rewardFlow=nil
  if flow.final then
   run.phase='end';run.ending='victory'
   return
  end
 end
 run.phase='reward'
end

function J.route(O,rev,kind)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='route','现在无法选择路线')
  local valid=false
  for _,option in ipairs(J.options(run))do if option==kind then valid=true end end
  assert(valid,'路线已失效')
  if kind=='shop' then
   run.shopVisits=(run.shopVisits or 0)+1
   run.shopSold={}
  end
  if kind=='camp' or kind=='chest' or kind=='shop' or kind=='event' then
   run.phase=kind
  else
   run.battleKind=kind
   run.phase='ready'
  end
  return true
 end)
end

function J.cancelFight(O,rev)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='ready','当前没有待开始的战斗')
  run.battleKind=nil;run.phase='route'
  return true
 end)
end

function J.fight(O,rev)
 return change(O,rev,function(v,run)
  assert(run and run.phase=='ready','当前没有待开始的战斗')
  local kind=run.battleKind
  local rules=Relics.combat(run)
  local battle,won=resolve(O,run,kind,v.serial,rules)
  local record={battle=battle,won=won,name=kind=='boss' and '妖王战' or '旅程战斗',returnMode='journey'}
  run.battleKind=nil
  if not won then
   run.streak=0;run.phase='end';run.ending='defeat'
   return record
  end
  run.wins=run.wins+1
  run.streak=(run.streak or 0)+1
  run.gold=run.gold+math.floor((kind=='elite' and 20 or 12)*rules.winGold/100)
  for _,card in ipairs(run.cards)do
   if card.hp>0 then
    local quarter=(card.experienceQuarter or 0)+rules.winXp
    card.growth=card.growth+math.floor(quarter/4)
    card.experienceQuarter=quarter%4
   end
  end
  local isBoss=kind=='boss'
  local elite=kind=='elite'
  local flow={treasures={},relic=(isBoss or elite) and kind or nil,final=isBoss and run.realm==#J.names}
  if elite and not run.runeOffered then
   flow.treasures[1]='rune';run.runeOffered=true
  end
  if isBoss and not flow.final then
   flow.treasures[#flow.treasures+1]=({'trump','fofa','trump'})[run.realm]
  end
  run.rewardFlow=flow
  if flow.final then grantFirstClear(O,v,run) end
  nextReward(run)
  return record
 end)
end

function J.relic(O,rev,key)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='relic','当前没有待选择的仙宝')
  run.relics=run.relics or {}
  if key then Relics.take(run,key) end
  local source=run.relicSource
  run.relicSource=nil;run.relicOffer=nil
  if source=='start' then run.phase='route'
  else nextReward(run) end
  return true
 end)
end

function J.treasure(O,rev,cardIndex)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='treasure','当前没有可分配的奖励')
  Treasures.assign(run,cardIndex)
  run.treasure=nil
  nextReward(run)
  return true
 end)
end

function J.rewardOptions(run)
 local options={}
 local pool=rewards[run.realm]
 local offset=(run.seed+run.floor+run.wins)%#pool
 for i=1,Relics.combat(run).lootCount do
  options[i]=pool[(offset+i-1)%#pool+1]
 end
 return options
end

function J.reward(O,rev,key)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='reward','当前没有可领取的战斗奖励')
  if key then
   local valid=false
   for _,option in ipairs(J.rewardOptions(run))do if key==option then valid=true end end
   assert(valid,'此道具不在当前奖励中')
   Items.add(run,key)
  else
   run.gold=run.gold+8
  end
  run.phase='cultivate'
  return true
 end)
end

function J.event(O,rev,accept)
 return change(O,rev,function(_,run)
  assert(run and (run.phase=='event' or run.phase=='eventResult'),'当前没有奇遇')
  if run.phase=='event' and accept then
   Events.apply(run,assert(Events.at(run)))
   run.phase='eventResult'
  else advance(run) end
  return true
 end)
end

function J.stock(run)
 return chestItems[1+((run.seed+run.floor+run.realm)%#chestItems)]
end

function J.shopOptions(run)
 local rows={}
 for i,key in ipairs(shopStock[run.realm])do
  rows[i]={key=key,price=Relics.shopPrice(run,Items.items[key].price),
   sold=run.shopBought==true or (run.shopSold or {})[key]==true}
 end
 return rows
end

function J.item(O,rev,selection)
 return change(O,rev,function(_,run)
  assert(run and J.canPlan(run),'当前不能操作背包')
  if selection.buy then
   assert(run.phase=='shop','当前没有商人')
   local goods
   for _,option in ipairs(J.shopOptions(run))do
    if option.key==selection.buy then goods=option;break end
   end
   assert(goods and not goods.sold,'此件商品已售出或不存在')
   assert(run.gold>=goods.price,'局内金币不足')
   Items.add(run,goods.key)
   run.gold=run.gold-goods.price
   run.shopSold=run.shopSold or {}
   run.shopSold[goods.key]=true
  elseif selection.sell then
   assert(run.phase=='shop','只能向商人出售道具')
   local key=assert((run.bag or {})[selection.index],'道具已不存在')
   run.gold=run.gold+Items.items[key].sell
   table.remove(run.bag,selection.index)
  else
   Items.use(run,selection.index,selection.target,selection.stat)
  end
  return true
 end)
end

function J.camp(O,rev,selection)
 return change(O,rev,function(_,run)
  assert(run and run.phase=='camp','当前没有可以休整的营地')
  local rules=Relics.combat(run)
  if selection.kind=='rest' then
   for _,card in ipairs(run.cards)do Items.heal(card,math.max(0,rules.rest)) end
  else
   local card=assert(run.cards[selection.index],'请选择一张卡牌')
   if selection.kind=='train' then
    assert(card.hp>0,'只能锻炼存活的卡牌')
    card.growth=card.growth+rules.training
   else
    assert(selection.kind=='revive' and card.hp==0,'只能复活阵亡的卡牌')
    card.hp=300
   end
  end
  advance(run)
  return true
 end)
end

function J.choice(O,rev,cardIndex)
 return change(O,rev,function(_,run)
  local phase=run and run.phase
  if phase=='chest' then
   if cardIndex~=0 then Items.add(run,J.stock(run)) end
  elseif phase=='shop' then
   run.shopBought=nil;run.shopSold=nil
  else
   assert(phase=='cultivate','当前没有可结算的培养')
   local card=run.cards[cardIndex]
   assert(card and card.hp>0,'请选择存活角色')
   card.growth=card.growth+2
   Items.heal(card,Relics.combat(run).winHeal)
   if card.growth>=8 then
    local nextID=card.evolution or card_hero_desc[card.resID].NextID
    if nextID and nextID~=0 and card.growth>=(card.nextGrowth or 8) then
     card.resID=nextID;card.evolution=nil;card.nextGrowth=card.growth+12
    end
   end
  end
  advance(run)
  return true
 end)
end

function J.abandon(O,rev)
 return change(O,rev,function(_,run)
  assert(run and run.phase~='end','没有正在进行的旅程')
  assert(not (run.rewardFlow and run.rewardFlow.final),'请先完成通关结算')
  run.phase='end';run.ending='abandoned'
  return true
 end)
end

return J
