-- v33: exact, read-only semantic catalog of the original 43 exclusive trumps.
-- This module declares effects; it does not choose combat formulas or mutate a
-- state/save. Unknown descriptions fail closed. Percentages remain percentages.
local C={version=1}
require('restable/card_trump_desc')
require('restable/card_trump_comm_desc')
require('restable/card_hero_desc')

local function clone(v)
  if type(v)~='table' then return v end
  local out={};for k,x in pairs(v)do out[k]=clone(x)end;return out
end
local function uint(v)return type(v)=='number'and v>=0 and v==math.floor(v)end
local function E(kind,params,trigger,duration,limit,symbols)
  return {kind=kind,params=params or {},trigger=trigger or 'passive',
    durationRounds=duration,limit=limit,symbols=symbols or {},supported=true}
end
local function U(percent)return E('ultimatePct',{percent=percent,target='self'},'onUltimateDamage')end
local function I(status)
  return E('immune',{status=status,all=status=='allNegative',target='self'},'onStatusApplied',nil,nil,
    {classification='negativeStatusClassification'})
end
local function G(name,percent,vague)
  return E('combo',{comboName=name,percent=percent,vagueValues=vague,target='groupMembers'},'onBattleStart',nil,nil,
    {baseValues='battleGroupTierValues',scope='battleGroupScope',stacking='battleGroupStacking'})
end
local function A(status,target,trigger,stats,duration,extra,symbols,limit)
  local p={status=status,target=target,stats=stats or {}}
  for k,v in pairs(extra or {})do p[k]=v end
  return E('applyStatus',p,trigger,duration,limit,symbols)
end

-- Definitions are selected only after the complete source sentence below has
-- matched. Numeric strings or a status word alone never activate a special rule.
local special={
 [1000]={U(100),I('allNegative')},
 [1100]={U(110),I('allNegative'),G('西游小分队',200)},
 [1200]={E('dispel',{target='healedTargets',negative=true,removableOnly=true},'afterNormal',nil,nil,
              {removableSet='dispelNegativeSet'}),
          A('mingzhou','healedTargets','afterUltimate',{physicalResistPct=20,magicResistPct=20},3,{negative=false})},
 [1300]={A('jielv','healedTargets','afterNormal',{damagePct=50},2,{negative=false})},
 [1400]={E('undying',{target='healedTargets',whileStatus='shenyou',minHP=1,
                     setupTrigger='afterUltimate',reactiveTeamHeal=true},'whileStatus',nil,nil,
                     {durationRounds='shenyouDuration',reactiveHeal='shenyouHealingCoefficient'})},
 [1500]={E('roundAttack',{target='self',every=3,percent=15,unlimitedStacks=true},'onRound',nil,nil,
                     {firstRound='roundAttackFirstRound',growthBase='roundAttackGrowthBase'}),I('swordCurse')},
 [2000]={A('biyue','self','afterUltimate',{magicResistPct=50,tenacityPct=50},nil,{negative=false},
                     {durationRounds='closedMoonDuration'})},
 [2010]={E('targetOverride',{target='allies',skill='ultimate',mode='all'},'selectTargets'),
          A('leihuo','healedTargets','afterUltimate',{criticalPct=8},3,{negative=false})},
 [2100]={A('douzhan','revivedTargets','afterRevive',{damagePct=100},4,{negative=false,
              evidenceConflict='boundSkillDescribesAttackInsteadOfAllDamage'})},
 [2110]={A('enci','healedTargets','afterUltimate',{receivedHealingPct=75},30,
              {negative=false,periodicHeal=true,previousReceivedHealingPct=50},
              {periodicHeal='enciHealingCoefficient',periodicInterval='enciHealingInterval'}),G('四大天王',50)},
 [2120]={E('skillLimit',{target='revivedTargets',mode='reborn',maxUses=2,healingPercent=75,
                       originalHealingReductionPercent=25},'onRevive',nil,2,
                       {baseHealing='resurrectionBaseHealing'})},
 [2130]={I('lightning'),
          E('aura',{target='allies',profs={3,2},stats={damagePct=100}},'onBattleStart',nil,nil,
              {lifetime='auraLifetime'}),
          A('waterShield','healedTargets','afterUltimate',{},2,{negative=false,convertSkillDamageToHealing=true},
              {conversionPercent='waterShieldConversionPercent',damageKinds='waterShieldDamageKinds'})},
 [2140]={E('skillLimit',{target='revivedTargets',mode='reborn',maxUses=2,
              afterReviveStatus={status='shenyou',durationRounds=2,undying=true,minHP=1,reactiveTeamHeal=true},
              evidenceConflict='boundSkillDescribesDouzhan4RoundsAndLogicDescSays1Use'},'onRevive',nil,2,
              {baseHealing='resurrectionBaseHealing',reactiveHeal='shenyouHealingCoefficient'})},
 [2150]={E('aura',{target='allies',profs={3,5},stats={magicResistPct=60,tenacityPct=60},firstRoundOnly=true},
              'onBattleStart',1,nil,{lifetime='auraLifetime'})},
 [3000]={A('jinling','attackTargets','afterUltimate',{activeHealingPct=-75},3,{negative=true}),G('天地无极',200)},
 [3010]={A('dongcha','attackTargets','afterUltimate',{damagePct=-50},3,
              {negative=true,bossImmune=true,evidenceConflict='boundSkillSays2Rounds'}),
          G('莲步净土',nil,{hp='巨量',attack='巨量'})},
 [3020]={A('kuangyi','self','afterCritical',{criticalPct=90},3,{negative=false}),I('buddhistSound')},
 [3030]={E('targetOverride',{target='enemies',skill='ultimate',mode='all'},'selectTargets')},
 [3040]={E('damageCondition',{target='attackTargets',hpBelow=30,percent=100},'onDamage',nil,nil,
              {inclusive='hpThresholdBoundary'})},
 [3050]={E('damageCondition',{target='attackTargets',statuses={'pig','bleed'},percent=100},'onDamage',nil,nil,
              {conditionOperator='pigAndBleedCondition',stacking='pigAndBleedStacking'})},
 [3060]={A('fengxing','self','afterUltimateCritical',{dodgePct=40},3,{negative=false}),
          G('神魔撼天',nil,{critical='极量'})},
 [3070]={A('bleed','attackTargets','afterUltimate',{},30,
              {negative=true,sealOnDeath=true,sealException='rulaiNirvana',extraEarthDamage=true},
              {periodicDamage='bleedDamageCoefficient',periodicInterval='bleedDamageInterval',
               earthDamagePct='bleedEarthDamageIncrease'})},
 [3080]={E('damageCondition',{target='attackTargets',hpAbove=90,percent=185},'onDamage',nil,nil,
              {inclusive='hpThresholdBoundary'}),G('少男时代',160)},
 [3090]={E('damageCondition',{target='attackTargets',status='swordCurse',percent=200},'onDamage'),
          G('唯吾独尊',nil,{attack='极量'})},
 [3100]={E('elementReduction',{target='self',profs={4,9},pvpPercent=90,pvePercent=60},'onIncomingDamage'),I('buddhistSound')},
 [3110]={E('undying',{target='self',untilRound=6,status='immortal'},'onBattleStart',6,nil,
              {minHP='undyingMinimumHP'})},
 [3120]={A('douzhanAndWaterShield','self','onHpBelow',{},4,
              {statuses={'douzhan','waterShield'},hpBelow=60,sameEffectsStack=false,dispellable=true,negative=false},
              {damagePct='lowHpDouzhanDamagePercent',conversionPercent='waterShieldConversionPercent'},1)},
 [3130]={E('immuneDamage',{target='self',damageKinds={'deathBlast','diamondRune'}},'onIncomingDamage'),
          E('revive',{target='self',timing='endRound',percent=1,maxTimes=3,requiresAlly=true},'onDeath',nil,3)},
 [4000]={E('dispel',{target='attackTargets',negative=false,buffs=true,removableOnly=true},'afterUltimate',nil,nil,
              {removableSet='dispelBuffSet'}),G('波涛汹涌',200)},
 [4010]={A('rongjia','attackTargets','afterUltimate',{tenacityPct=-30,hitPct=-30},8,{negative=true,bossImmune=true})},
 [4020]={A('pojia','attackTargets','afterUltimate',{physicalResistPct=-50,magicResistPct=-50},8,{negative=true})},
 [4030]={U(50),G('红莲暗炎',200)},
 [4040]={E('leech',{target='self',maximumPercent=100,previousMaximumPercent=32,replacesExisting=true},'onDamage',nil,nil,
              {percent='baiJingJingLifestealBySkillLevel'})},
 [4050]={E('targetOverride',{target='enemies',skill='normal',mode='extraRandom',count=1,excludeExisting=true},'selectTargets'),
          G('天崩地裂',100)},
 [4060]={E('targetOverride',{target='enemies',skill='normal',mode='all'},'selectTargets')},
 [4090]={E('deathBlast',{target='killer',currentHpPercent=90,cap=300000,ignoreDefence=true},'onDeath')},
 [4100]={E('deathBlast',{target='killer',currentHpPercent=90,cap=300000,ignoreDefence=true},'onDeath')},
 [4110]={A('pig','attackTargets','afterNormal',{},nil,{negative=true,chancePercent=50,bossImmune=true},
              {durationRounds='pigDuration',statusProperties='pigStatusProperties'}),I('buddhistSound')},
 [4120]={I('allNegative'),E('leech',{target='allies',includeSelf=true,percent=15,excludeExisting=true,
              excludeSupportFriend=true},'onDamage',nil,nil,{lifetime='auraLifetime'})},
 [4130]={E('revive',{target='self',percent=1,maxTimes=3,requiresAlly=true},'onDeath',nil,3,
              {timing='yanluoReviveTiming'})},
 [4140]={A('lightning','attacker','onTakenCritical',{},nil,{negative=true,bossImmune=true},
              {durationRounds='reactiveLightningDuration',statusProperties='reactiveLightningProperties'}),
          E('aura',{target='allies',profs={9},stats={damagePct=50,healingPct=50}},'onBattleStart',nil,nil,
              {lifetime='auraLifetime'})},
 [4150]={I('root'),E('aura',{target='enemies',stats={criticalExtraDamagePct=-100}},'onBattleStart',nil,nil,
              {lifetime='auraLifetime',criticalMultiplier='criticalExtraDamageInterpretation'})},
 [4160]={E('revive',{target='allFireOnField',profs={4},includeSelf=true,timing='immediate',chancePercent=60,
              percent=100,maxTimes=3,perCard=true,sealable=true},'onDeath',nil,3,
              {targetCamp='fireRevivalScope',lifetime='auraLifetime'})}
}
local stage5={
 [2140]={E('undying',{target='self',status='invincible',fullTeam=true,untilRound=6,breakOnAllyDeath=true},
              'onBattleStart',6,nil,{rosterCount='fullTeamRosterCount'})},
 [2150]={I('allBleed')},
 [3120]={E('physicalAttackPct',{percent=12,target='self'}),
          E('elementReduction',{target='self',profs={3},percent=75},'onIncomingDamage')},
 [4140]={E('physicalResistPct',{percent=12,target='self'}),I('lightning')}
}

local exact={
 [1000]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[必杀伤害提高100%，免疫一切负面效果]=],
 },
 [1100]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[必杀伤害提高110%，免疫一切负面效果；西游小分队组合属性提高200%]=],
 },
 [1200]={
  [1]=[=[最终治疗+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[普通技能可以驱散大部分负面效果；必杀技能可增加被治疗者的所有抗性20%，持续3回合]=],
 },
 [1300]={
  [1]=[=[最终伤害+150]=],
  [5]=[=[法攻+12%]=],
  [10]=[=[普通技能治疗附带【戒律】效果：提高50%所有伤害，持续2回合]=],
 },
 [1400]={
  [1]=[=[最终治疗+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[神佑效果持续期间拥有者不会被杀死，至少保留1点生命]=],
 },
 [1500]={
  [1]=[=[最终伤害+260]=],
  [5]=[=[物攻+12%]=],
  [10]=[=[每3回合增加15%的最终攻击力，无限叠加。免疫剑咒。]=],
 },
 [2000]={
  [1]=[=[最终治疗+100]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[释放必杀技能后给自己施法增益效果【闭月】，获取额外50%的法抗和韧性]=],
 },
 [2010]={
  [1]=[=[最终治疗+140]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[必杀技能可作用全体，且附带增加8%暴击率【雷火】效果，持续3回合]=],
 },
 [2100]={
  [1]=[=[最终治疗+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[使复活目标获取【斗战】效果：所有伤害提高100%，持续4回合]=],
 },
 [2110]={
  [1]=[=[最终治疗+140]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[【恩赐】增益效果略微提升且持续时间变为30回合；四大天王组合属性提高50%]=],
 },
 [2120]={
  [1]=[=[最终治疗+300]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[单场战斗复活次数增加到2，但复活初始生命降低25%]=],
 },
 [2130]={
  [1]=[=[最终治疗+300]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[免疫雷击。友方水系和木系卡牌伤害提高100%，且【水盾】增益效果持续时间提高到2回合。]=],
 },
 [2140]={
  [1]=[=[物抗+10%]=],
  [5]=[=[满阵容开场无敌6回合，队友死亡则无敌消失]=],
  [10]=[=[被复活队友将处于【神佑】（含不死效果），持续2回合，另外复活技能每场战斗将可以使用2次]=],
 },
 [2150]={
  [1]=[=[物攻+10%]=],
  [5]=[=[免疫所有类型的【流血】效果]=],
  [10]=[=[友方全体水属性和土属性卡牌首回合法术抗性提高60%，韧性提高60%]=],
 },
 [3000]={
  [1]=[=[最终伤害+150]=],
  [5]=[=[法抗+20%]=],
  [10]=[=[必杀技能附带【金铃】效果：降低主动治疗75%，持续3回合；天地无极组合属性提高200%]=],
 },
 [3010]={
  [1]=[=[最终伤害+180]=],
  [5]=[=[物攻+16%]=],
  [10]=[=[必杀技能附带【洞察】效果：降低目标50%伤害能力（对BOSS无效），持续3回合；莲步净土组合属性追加巨量+生命，巨量+攻击]=],
 },
 [3020]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[技能暴击后获取【狂意】效果：暴击率+90%，持续3回合。同时自身免疫梵音]=],
 },
 [3030]={
  [1]=[=[最终伤害+160]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[必杀技能可以攻击全体敌人]=],
 },
 [3040]={
  [1]=[=[最终伤害+160]=],
  [5]=[=[命中+20%]=],
  [10]=[=[针对低血量（30%以下）目标的伤害提高100%]=],
 },
 [3050]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[对变猪和流血目标伤害额外提高100%]=],
 },
 [3060]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[闪避+12%]=],
  [10]=[=[必杀暴击后获取【风行】效果：闪避率+40%，持续3回合；神魔撼天组合属性追加极量+暴击]=],
 },
 [3070]={
  [1]=[=[最终伤害+310]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[流血效果持续30回合，在该效果下被击杀的卡牌将被封印，无法复活（对如来的涅槃无效）]=],
 },
 [3080]={
  [1]=[=[最终伤害+160]=],
  [5]=[=[命中+20%]=],
  [10]=[=[针对高血量（90%以上）目标的伤害提高185%；少男时代组合属性提高160%]=],
 },
 [3090]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[韧性+20%]=],
  [10]=[=[对中【剑咒】负面效果的目标伤害提高200%；唯吾独尊组合追加极量+攻击]=],
 },
 [3100]={
  [1]=[=[最终伤害+260]=],
  [5]=[=[物攻+12%]=],
  [10]=[=[PVP(玩家对战）中受到火系和雷系的伤害降低90%，PVE（副本）中降低60%。免疫梵音。]=],
 },
 [3110]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[物攻+12%]=],
  [10]=[=[战斗中前六回合内，镇元子仙遁护体，无法被击杀。]=],
 },
 [3120]={
  [1]=[=[最终伤害+200]=],
  [5]=[=[物攻+12%，受到的水系伤害降低75%。]=],
  [10]=[=[战斗中首次生命低于60%时，将获取一次【斗战】和【水盾】效果，同效果不叠加，可驱散，持续4回合（每次战斗仅生效一次）]=],
 },
 [3130]={
  [1]=[=[最终伤害+500]=],
  [5]=[=[物攻+20%]=],
  [10]=[=[免疫法宝自爆伤害和金刚符文伤害。死亡后将在回合结束时复活(需要至少一名存活队友），恢复1%血量，每场战斗最多复活3次]=],
 },
 [4000]={
  [1]=[=[最终伤害+140]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[必杀技能可清除敌方身上的增益效果（不可驱散的效果除外）；波涛汹涌组合属性提高200%]=],
 },
 [4010]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[命中+20%]=],
  [10]=[=[必杀技能附带降低30%韧性和命中的【熔甲】效果（对BOSS无效），持续8回合]=],
 },
 [4020]={
  [1]=[=[最终伤害+260]=],
  [5]=[=[法抗+16%]=],
  [10]=[=[必杀技能附带降低50%抗性的【破甲】效果，持续8回合]=],
 },
 [4030]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[法攻+12%]=],
  [10]=[=[必杀技能伤害提高50%；红莲暗炎组合属性提高200%]=],
 },
 [4040]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[韧性+12%]=],
  [10]=[=[吸血百分比极大幅度提高（最高由32%提高到100%）]=],
 },
 [4050]={
  [1]=[=[最终伤害+170]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[普通技能可以额外随机攻击一个其他目标；天崩地裂组合属性提高100%]=],
 },
 [4060]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[韧性+12%]=],
  [10]=[=[普通技能可以攻击全体目标]=],
 },
 [4090]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[法攻+12%]=],
  [10]=[=[被击杀后令击杀者损失当前90%的生命值（伤害上限30W，无视防御）]=],
 },
 [4100]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[法攻+12%]=],
  [10]=[=[被击杀后令击杀者损失当前90%的生命值（伤害上限30W，无视防御）]=],
 },
 [4110]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[闪避+16%]=],
  [10]=[=[普通攻击有50%概率将目标变猪（对BOSS无效）。自身免疫梵音]=],
 },
 [4120]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[法攻+12%]=],
  [10]=[=[免疫一切负面效果。全体队友和自己所有伤害技能附带15%的吸血效果，对已具备吸血效果的技能无效（对助战好友无效）]=],
 },
 [4130]={
  [1]=[=[最终伤害+300]=],
  [5]=[=[物抗+12%]=],
  [10]=[=[死亡后可以自动复生3次，每次复生回复1%的生命，复活时场上必须还存在其他己方卡牌]=],
 },
 [4140]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[物抗+12%，免疫雷击效果。]=],
  [10]=[=[对自己造成暴击的敌方卡牌将被附加【雷击】效果（对BOSS无效），同时战斗中己方雷系卡牌伤害和治疗增加50%。]=],
 },
 [4150]={
  [1]=[=[最终伤害+100]=],
  [5]=[=[法抗+12%]=],
  [10]=[=[免疫【定身】效果。战斗中压制对方，减少敌方所有单位100%的暴击额外伤害倍率]=],
 },
 [4160]={
  [1]=[=[最终伤害+200]=],
  [5]=[=[法攻+20%]=],
  [10]=[=[战斗中，上场的所有火系卡牌（包括自己）有60%概率在死亡后立刻满血复活（可封印），每张卡牌最多可以复活3次]=],
 },
}

local statKinds={['最终伤害']='finalDamage',['最终治疗']='finalHeal',
 ['物攻']='physicalAttackPct',['法攻']='magicAttackPct',['物抗']='physicalResistPct',
 ['法抗']='magicResistPct',['命中']='hitPct',['闪避']='dodgePct',['韧性']='tenacityPct'}
local function decodeBasic(text)
  for word,kind in pairs(statKinds)do
    local percent=kind~='finalDamage'and kind~='finalHeal'
    local number=text:match('^'..word..'%+(%d+)'..(percent and '%%'or '')..'$')
    if number then
      return {E(kind,{target='self',[percent and 'percent'or 'value']=tonumber(number)})}
    end
  end
end
local function unsupported(reason,source)
  return {kind='unsupported',params={},symbols={},supported=false,reason=reason,source=source}
end
function C.decode(trumpID,level,text)
  local source={trumpID=trumpID,level=level,rowID=trumpID*1000+level,text=text}
  local expected=exact[trumpID]and exact[trumpID][level]
  if not expected or type(text)~='string'or text~=expected then
    return {unsupported('unknown_or_changed_description',source)}
  end
  local template=level==10 and special[trumpID]or(level==5 and stage5[trumpID])or decodeBasic(text)
  if not template then return {unsupported('description_has_no_declared_rule',source)}end
  local effects=clone(template)
  for i,e in ipairs(effects)do
    e.source=clone(source);e.source.effectIndex=i
    e.scope=e.params.target or 'self'
  end
  return effects
end

local function buildCatalog()
  local out={byTrumpID={},list={},rows={},unsupported={},counts={trumps=0,rows=0,effects=0}}
  for key,row in pairs(card_trump_desc)do
    if type(row)=='table'and uint(row.TrumpID)and row.TrumpID>0 and uint(row.Level)and row.Level>=1 and row.Level<=10
      and key==row.TrumpID*1000+row.Level and row.ID==key then
      local t=out.byTrumpID[row.TrumpID]
      if not t then
        t={trumpID=row.TrumpID,id=row.TrumpID,name=row.Name,heroID=row.HeroID,
          characterID=row.HeroID%1000,maxLevel=row.LevelMax,levels={},stages={}}
        out.byTrumpID[row.TrumpID]=t;out.list[#out.list+1]=t
      end
      t.levels[row.Level]=clone(row)
    else
      out.unsupported[#out.unsupported+1]={reason='invalid_original_row',rowKey=key}
    end
  end
  table.sort(out.list,function(a,b)return a.trumpID<b.trumpID end)
  for _,t in ipairs(out.list)do
    for _,level in ipairs({1,5,10})do
      local raw=t.levels[level]
      local effects=C.decode(t.trumpID,level,raw and raw.SealDesc or nil)
      local row={trumpID=t.trumpID,level=level,rowID=t.trumpID*1000+level,name=t.name,
        heroID=t.heroID,characterID=t.characterID,text=raw and raw.SealDesc or nil,
        fields=raw,effects=effects,supported=true,unsupported={}}
      for _,e in ipairs(effects)do
        if not e.supported then row.supported=false;row.unsupported[#row.unsupported+1]=e end
      end
      if not row.supported then out.unsupported[#out.unsupported+1]=row end
      t.stages[level]=row;out.rows[#out.rows+1]=row
      out.counts.effects=out.counts.effects+#effects
    end
  end
  out.counts.trumps=#out.list;out.counts.rows=#out.rows
  return out
end

-- Private static index. Public queries receive detached values; callers cannot
-- mutate templates through a returned catalog/owned/forCard result. Compare the
-- original table by value, including removed/added fields and rows, so edits in
-- a development runtime invalidate the whole index rather than mixing epochs.
local cached,sourceCopy,sourceRoot,commonCopy,commonRoot
local revision=0
local function same(a,b)
  if type(a)~=type(b)then return false end
  if type(a)~='table'then return a==b end
  for k,v in pairs(a)do if not same(v,b[k])then return false end end
  for k in pairs(b)do if a[k]==nil then return false end end
  return true
end
local staticScope=0
local staticOwnership
local readBoundary
-- Coroutine job swaps its private read scope out before yielding to the engine.
-- Both original content checks still execute before disk commit.
function C.swapReadScope(value)
 local old={staticScope,staticOwnership,readBoundary}
 value=value or {};staticScope=value[1]or 0;staticOwnership=value[2];readBoundary=value[3]
 return old
end
local function index()
  if staticScope>0 or readBoundary and readBoundary.checked then assert(cached and sourceRoot==card_trump_desc,'静态法宝配置在计算中改变');return cached end
  if not cached or sourceRoot~=card_trump_desc or commonRoot~=card_trump_comm_desc or not same(sourceCopy,card_trump_desc)or not same(commonCopy,card_trump_comm_desc)then
    local nextIndex=buildCatalog()
    sourceCopy=clone(card_trump_desc);sourceRoot=card_trump_desc;commonCopy=clone(card_trump_comm_desc);commonRoot=card_trump_comm_desc;cached=nextIndex;revision=revision+1
  end
  if readBoundary then readBoundary.checked=true;readBoundary.epoch=revision end
  return cached
end
function C.catalog()return clone(index())end
-- A synchronous, non-yielding calculation owns this read scope. Full content
-- checks at BOTH ends reject in-place edits; all queries inside reuse the same
-- read-only index. No save/commit occurs inside the scoped calculation.
function C.withStatic(fn,...)
  local outer=staticScope==0
  if outer then index();staticOwnership=nil end
  local epoch=revision;staticScope=staticScope+1
  local args={...};local count=select('#',...);local results
  local function pack(...)return {n=select('#',...),...}end
  local ok,err=xpcall(function()results=pack(fn(unpack(args,1,count)))end,debug.traceback)
  staticScope=staticScope-1
  if outer then staticOwnership=nil end
  if not ok then error(err,0)end
  if outer then index();assert(epoch==revision,'静态法宝配置在计算中改变')end
  return unpack(results,1,results.n)
end
-- Request compute phase only: the first actual static read checks contents;
-- nested pure calculations reuse that index. The second complete check runs
-- BEFORE the caller may commit. Read-only requests with no static reads do no
-- scan. No yields or disk commits are allowed inside this boundary.
function C.withBoundary(fn,...)
 assert(not readBoundary,'法宝配置读取边界不能嵌套')
 readBoundary={};local args={...};local n=select('#',...);local result
 local function pack(...)return {n=select('#',...),...}end
 local ok,err=xpcall(function()result=pack(fn(unpack(args,1,n)))end,debug.traceback)
 local frame=readBoundary;readBoundary=nil
 if not ok then error(err,0)end
 if frame.checked then index();assert(frame.epoch==revision,'静态法宝配置在计算中改变')end
 return unpack(result,1,result.n)
end
-- Original configuration is static for an executing battle. Full public
-- validation / snapshot creation checks it by value through owned(). Hot reload
-- tools must invalidate BEFORE publishing in-place edits; no hot reload is
-- performed by the game. APK/module reload naturally starts a new index.
function C.invalidate()cached=nil;sourceCopy=nil;sourceRoot=nil;revision=revision+1 end
function C.revision()
  if sourceRoot and sourceRoot~=card_trump_desc then C.invalidate()end
  return revision
end
-- Verify source contents before using a value-keyed pure profile.
function C.checkedRevision()index();return revision end
function C.supportRows()return C.catalog().rows end

function C.owned(state)
  local all=index()
  local out={list={},byTrumpID={},common={},unsupported={},base={hp=0,atk=0}}
  local list=state and state.Trump and state.Trump.list or {}
  if type(list)~='table'then
    out.unsupported[1]={reason='invalid_ownership_list'};return out
  end
  local counts={}
  for _,v in ipairs(list)do if type(v)=='table'and uint(v.id)then counts[v.id]=(counts[v.id]or 0)+1 end end
  for _,v in ipairs(list)do
    if type(v)~='table'or not uint(v.id)or not uint(v.level)or v.level<1 then
      out.unsupported[#out.unsupported+1]={reason='invalid_owned_trump'}
    elseif counts[v.id]~=1 then
      out.unsupported[#out.unsupported+1]={reason='duplicate_owned_trump',trumpID=v.id}
    elseif v.id==1 or v.id==2 then
      local row=card_trump_comm_desc[v.id*1000+v.level]
      if row then out.common[#out.common+1]=clone(row)
      else out.unsupported[#out.unsupported+1]={reason='unknown_common_level',trumpID=v.id,level=v.level}end
    else
      local spec=all.byTrumpID[v.id];local row=spec and spec.levels[v.level]
      if not row then
        out.unsupported[#out.unsupported+1]={reason='unknown_owned_trump_or_level',trumpID=v.id,level=v.level}
      else
        local item={trumpID=v.id,id=v.id,level=v.level,name=spec.name,heroID=spec.heroID,
          characterID=spec.characterID,effects={},stages={},unsupported={},
          base={hp=row.HpGain,atk=row.AtkGain,gainRateAdd=row.GainRateAdd},fields=clone(row)}
        for _,level in ipairs({1,5,10})do if level<=v.level then
          local stage=clone(spec.stages[level]);item.stages[#item.stages+1]=stage
          for _,e in ipairs(stage.effects)do
            if e.supported then item.effects[#item.effects+1]=e
            else item.unsupported[#item.unsupported+1]=e;out.unsupported[#out.unsupported+1]=e end
          end
        end end
        out.list[#out.list+1]=item;out.byTrumpID[v.id]=item
        out.base.hp=out.base.hp+(row.HpGain or 0);out.base.atk=out.base.atk+(row.AtkGain or 0)
      end
    end
  end
  table.sort(out.list,function(a,b)return a.trumpID<b.trumpID end)
  table.sort(out.common,function(a,b)return a.TrumpID<b.TrumpID end)
  return out
end

-- Internal immutable ownership projection. Scope lifetime is one synchronous
-- pure calculation, and both source tables are checked at its exit. Every card
-- still gets an independent profile; HP/RNG/status never enter this cache.
function C.profileOwned(frozen)
  if staticScope==0 then return C.owned({Trump={list=frozen}})end
  if not staticOwnership or not same(staticOwnership.key,frozen)then
    staticOwnership={key=clone(frozen),value=C.owned({Trump={list=frozen}})}
  end
  return staticOwnership.value
end
function C.forCard(state,card)
  local resID=card and(card.resID or card.m_iResID)
  local hero=resID and card_hero_desc[resID]
  local out={characterID=resID and resID%1000 or nil,trumpID=0,level=0,effects={},stages={},unsupported={},
    base={hp=0,atk=0,gainRateAdd=0},active=false}
  if not hero or hero.Type~=1 then return out end
  local ownership=C.owned(state)
  out.base.hp=ownership.base.hp;out.base.atk=ownership.base.atk
  for _,v in ipairs(ownership.list)do if v.characterID==out.characterID then
    out.trumpID=v.trumpID;out.level=v.level;out.effects=clone(v.effects);out.stages=clone(v.stages)
    out.unsupported=clone(v.unsupported);out.base.gainRateAdd=v.base.gainRateAdd;out.active=true
    return out
  end end
  return out
end
return C
