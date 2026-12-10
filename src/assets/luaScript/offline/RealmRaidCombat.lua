local R={}
local Wire=require('offline/BattleEffectWire')
local Fofa=require('offline/FofaEffects')
local bosses={
 {id=22500302,guards={23300100,23300204},kind='shield',trait='水盾转化',resist={42,30},attack=85},
 {id=22500100,guards={23300300,23300202},kind='bone',trait='白骨重生',resist={12,38},attack=95},
 {id=22500102,guards={23200310,23200407},kind='pig',trait='变形控场',resist={18,46},attack=84},
 {id=22500301,guards={23300200,23300400},kind='dispel',trait='驱散压制',resist={12,38},attack=100},
 {id=22500403,guards={23300310,23300311},kind='bleed',trait='流血斩杀',resist={32,14},attack=116},
 {id=22500206,guards={23300305,23300306},kind='leech',trait='吸血剑咒',resist={25,32},attack=100},
 {id=22500312,guards={23300103,23300304},kind='hunt',trait='负面猎杀',resist={24,11},attack=125},
}
-- These multipliers balance the standalone encounter. The public client
-- labels the tiers and traits, with final stats supplied by its server.
local hpScale={5,8,12,18,27,40,62,90,132,192}
local atkScale={2,3,4,5,7,9,12,15,19,24}
local positions={1,3,5}

function R.boss(day)
 return bosses[(day+3)%#bosses+1]
end

function R.enemies(O,boss,difficulty,carried)
 local enemies={}
 local ids={boss.guards[1],boss.guards[2],boss.id}
 for index,id in ipairs(ids)do
  local h=assert(card_hero_desc[id],'三界讨伐缺少敌阵卡牌')
  local pos=positions[index]
  local main=index==3
  local base=O.card(id,math.min(h.MaxLevel,46+difficulty*7),880000+pos)
  local maxhp=math.floor(base.hp*hpScale[difficulty]*(main and 3 or 0.7))
  local atk=math.floor(base.atk*atkScale[difficulty]*(main and boss.attack/100 or 0.6))
  local old=carried and carried[pos]
  assert(not old or(old.id==id and old.hp>=0 and old.hp<=maxhp),'三界讨伐接战档案不一致')
  enemies[index]={
   instID=base.instID,camp=1,pos=pos,resid=id,base=base,prof=h.Prof,
   hp=old and old.hp or maxhp,maxhp=maxhp,atk=atk,skill=h.NormalSkillID,ulti=h.UltiSkillID,
   skillLevel=math.min(h.MaxUltiSkillLevel,math.max(1,math.floor((difficulty+2)/2))),
   boss=main,raidRole=main and boss.kind or (boss.kind=='hunt' and 'guard' or nil),
   raidRevived=old and old.revived or 0,
   raidStats=main and {physicalResistPct=boss.resist[1],magicResistPct=boss.resist[2]}
    or {physicalResistPct=10,magicResistPct=10},
  }
 end
 return enemies
end

function R.begin(ctx,E,out)
 local round=ctx.saved.round
 if (round-1)%4~=0 then return end
 for _,u in ipairs(ctx.enemies)do
  if u.raidRole=='shield' and u.hp>0 then
   E.apply(ctx,u,u,'waterShield',{},2,{negative=false},out)
  end
 end
end

local function plagued(target)
 for _,status in pairs(target.fx.statuses)do if status.negative then return true end end
 return false
end

function R.targets(ctx,u,targets,enemies,ultimate)
 if u.raidRole~='hunt' or ultimate then return targets end
 local chosen
 for _,enemy in ipairs(enemies)do
  if enemy.hp>0 and plagued(enemy) and
    (not chosen or enemy.hp*chosen.maxhp<chosen.hp*enemy.maxhp or
     enemy.hp*chosen.maxhp==chosen.hp*enemy.maxhp and enemy.pos<chosen.pos)then
   chosen=enemy
  end
 end
 return chosen and {chosen} or targets
end

function R.beforeDamage(u,target,ultimate,stats)
 local up=0
 local suppress=u.fx.statuses.raidSuppress
 if suppress and not ultimate then up=up-30 end
 if u.raidRole=='bleed' and target.hp*100<target.maxhp*30 then up=up+50 end
 if u.raidRole=='hunt' and plagued(target) then up=up+50 end
 stats.damagePct=(stats.damagePct or 0)+up
end

function R.hit(ctx,E,u,target,ultimate,out)
 local kind=u.raidRole
 if not kind or target.hp<=0 then return end
 if kind=='pig' and ultimate then
  E.apply(ctx,u,target,'pig',{physicalResistPct=-25,magicResistPct=-25},1,
   {negative=true,chancePercent=60},out)
 elseif kind=='dispel' then
  Fofa.dispel(ctx,E,u,target,false,out)
  if target.pos>=4 then E.apply(ctx,u,target,'raidSuppress',{},2,{negative=true},out) end
 elseif kind=='bleed' then
  E.apply(ctx,u,target,'bleed',{},2,{negative=true,maxHpPercent=12,dispellable=true},out)
 elseif kind=='leech' then
  E.apply(ctx,u,target,'swordCurse',{receivedHealingPct=-50,physicalAttackPct=-25,magicAttackPct=-25},
   2,{negative=true},out)
 elseif kind=='guard' then
  E.apply(ctx,u,target,'weakness',{damageReductionPct=-20},2,{negative=true},out)
 end
end

function R.afterAction(ctx,u,total,out)
 if u.raidRole~='leech' or u.hp<=0 or total<=0 or Fofa.blocksSpecialHealing(ctx,u)then return end
 local n=math.min(u.maxhp-u.hp,math.floor(total*0.35))
 if n>0 then
  u.hp=u.hp+n
  out[#out+1]=Wire.life(u,ctx.pb,'heal',n)
 end
end

return R
