-- New local designs; only evolved identities receive the fourth-stage effects.
local X={version=1}
local function copy(t)local out={};for k,v in pairs(t)do out[k]=type(v)=='table'and copy(v)or v end;return out end
local function normal(p)return {kind='normalIncrease',percent=p}end
local function regen(p)return {kind='roundRegenGrowth',healPercent=p,damageStep=0}end
local function guard(step,cap)return {kind='roundGuard',step=step,cap=cap}end
local function heal(p,n)return {kind='healing',skill='both',percent=p,count=n}end
local function leech(p)return {kind='normalLeech',percent=p}end
local function immune(s)return {kind='immune',status=s}end
local function hp(p)return {kind='normalHpExtra',percent=p,pvpDivisor=2,critical=false}end
local dispel={kind='normalDispel'}
X.designs={
 [130]={name='观音·慈航圣尊',title='莲华济世',text='普通与必杀治疗在原佛法基础上再提高50%，治疗目标数提升至3个。普通治疗命中后必定附加双抗提高20%的明咒，持续2回合。',effects={heal(50,3),{kind='normalBlessing',chance=100,percent=20,duration=2}}},
 [140]={name='玉帝·昊天帝君',title='天宫永固',text='免疫流血；每轮结束回复自身生命上限15%的生命。原有神佑及额外神佑效果保留。',effects={immune('bleed'),regen(15)}},
 [150]={name='李天王·镇天塔尊',title='玲珑镇界',text='免疫流血；受到的非特殊技能伤害每回合降低5%，最高降低30%。原有首次低血无敌保留。',effects={immune('bleed'),guard(5,30)}},
 [200]={name='嫦娥·广寒月神',title='月魄凝霜',text='闪避提高25%，普通技能伤害提高50%；原有前三回合强化与冰锥驱散保留。',effects={{kind='stats',dodgePct=25},normal(50)}},
 [201]={name='王母·瑶池圣母',title='瑶池玉露',text='普通和必杀治疗量提高50%，治疗目标数提升至3个；普通治疗必定附加双抗提高20%的明咒，持续2回合。',effects={heal(50,3),{kind='normalBlessing',chance=100,percent=20,duration=2}}},
 [210]={name='南极仙翁·长生帝君',title='寿星护命',text='免疫流血；首次生命低于40%时进入无敌，持续2回合，每场一次。原有满血复活与斗战保留。',effects={immune('bleed'),{kind='lowInvincible',threshold=40,limit=1,duration=2}}},
 [211]={name='多闻·北天宝伞',title='宝伞遮天',text='非特殊技能伤害每回合降低5%，最高降低30%；普通技能伤害提高50%。原有最多三次概率涅槃保留。',effects={guard(5,30),normal(50)}},
 [212]={name='文殊·慧剑圣尊',title='慧光济世',text='普通与必杀治疗提高50%，治疗目标数提升至2个；普通治疗必定附加双抗提高20%的明咒，持续2回合。原满血复活保留。',effects={heal(50,2),{kind='normalBlessing',chance=100,percent=20,duration=2}}},
 [213]={name='地藏·幽冥愿王',title='幽冥镇魂',text='普通技能附加自身当前生命20%的无视防御伤害（PVP减半，不暴击），并清除命中目标可驱散的增益。原水盾保留。',effects={hp(20),copy(dispel)}},
 [214]={name='弥勒·未来佛祖',title='笑纳万法',text='普通技能伤害提高60%，按普通技能实际伤害的30%回复自身生命；原惩戒反伤与复活技能保留。',effects={normal(60),leech(30)}},
 [215]={name='龙王·沧海帝君',title='沧海龙吟',skill='龙吟破浪',target=6,text='普通技能替换为龙吟破浪：物理攻击全体敌人，普通技能伤害提高20%，命中后驱散可驱散增益。原驱散后护持保留。',effects={normal(20),copy(dispel)}},
 [304]={name='奎木狼·天狼星君',title='天狼噬月',skill='天狼斩阵',target=1,text='普通技能替换为天狼斩阵：物理攻击敌方前排，无前排时攻击存活后排；按实际普通伤害的25%回复生命。原前排法伤保护保留。',effects={leech(25)}},
 [305]={name='增长·南天剑尊',title='诛邪破佑',text='命中提高30%，技能伤害提高20%；普通技能命中后驱散可驱散增益。原必杀破除不死保留。',effects={{kind='stats',hitPct=30,damagePct=20},copy(dispel)}},
 [306]={name='六耳·通天灵圣',title='双生破军',skill='双影连击',target=7,text='普通技能替换为双影连击：物理攻击随机两个敌人，普通技能伤害提高50%。原阳、阴、金伤害减免保留。',effects={normal(50)}},
 [307]={name='广目·西天龙尊',title='龙睛巡天',skill='龙睛三击',target=8,text='普通技能替换为龙睛三击：物理攻击随机三个敌人，普通技能伤害提高30%。原必杀针对狂暴符文强化保留。',effects={normal(30)}},
 [308]={name='巨灵·开天神将',title='开山裂地',text='普通技能附加自身当前生命25%的无视防御物理伤害（PVP减半，不暴击）。原前六回合强化保留。',effects={hp(25)}},
 [310]={name='哪吒·三坛战神',title='三头六臂',skill='三坛破阵',target=8,text='普通技能替换为三坛破阵：物理攻击随机三个敌人，普通技能伤害提高30%。原闪避与暴击强化保留。',effects={normal(30)}},
 [311]={name='镇元·万寿地仙',title='地书养元',text='免疫雷击；每轮结束回复自身生命上限15%的生命。原前六回合伤害递增保留。',effects={immune('lightning'),regen(15)}},
 [312]={name='赤脚·踏天真仙',title='踏云回元',text='普通技能伤害提高50%，按普通实际伤害的40%回复生命。原逐回合减伤保留。',effects={normal(50),leech(40)}},
 [313]={name='大鹏·金翅天尊',title='扶摇破阵',skill='金翅掠阵',target=2,text='普通技能替换为金翅掠阵：物理攻击后排，无后排时攻击存活前排，普通技能伤害提高50%。原开场全队狂暴保留。',effects={normal(50)}},
 [401]={name='铁扇·芭蕉仙后',title='风火焚阵',skill='芭蕉烈风',target=6,text='普通技能替换为芭蕉烈风：法术攻击全体，普通技能伤害提高30%，命中后驱散可驱散增益。原熔甲强化保留。',effects={normal(30),copy(dispel)}},
 [402]={name='玄女·九天战圣',title='玄天破煞',skill='玄天三斩',target=8,text='普通技能替换为玄天三斩：法术攻击随机三个敌人；命中提高30%。原对负面目标的暴击伤害强化保留。',effects={{kind='stats',hitPct=30}}},
 [403]={name='红孩儿·三昧圣童',title='三昧焚天',skill='三昧燎原',target=2,text='普通技能替换为三昧燎原：法术攻击敌方后排，无后排时攻击存活前排，普通技能伤害提高50%。原火系人数强化保留。',effects={normal(50)}},
 [404]={name='白晶晶·白骨灵后',title='白骨重生',text='每场死亡后必定涅槃一次，回复100%生命（可被封印阻止）；普通技能按实际伤害30%回复生命。原前排减伤保留。',effects={{kind='selfRevive',chance=100,limit=1,hpPercent=100},leech(30)}},
 [405]={name='玉玲珑·玲珑星主',title='星华护身',text='开场前三回合技能伤害额外提高50%，受到的所有伤害降低20%。原全程伤害提高与攻击驱散保留。',effects={{kind='opening',rounds=3,damage=50,allReduction=20}}},
 [409]={name='急如火·焚天炎君',title='燎原不息',skill='燎原火雨',target=6,text='普通技能替换为燎原火雨：法术攻击全体，普通技能伤害提高30%；非特殊技能伤害每回合降低5%，最高25%。原阵亡流血保留。',effects={normal(30),guard(5,25)}},
 [410]={name='快如风·御风圣君',title='长风破咒',skill='长风破咒',target=6,text='普通技能替换为长风破咒：法术攻击全体，普通技能伤害提高30%，命中后清除可驱散增益。原阵亡虚弱保留。',effects={normal(30),copy(dispel)}},
 [411]={name='持国·东天琴尊',title='天音养元',text='每轮结束回复自身生命上限15%的生命，普通技能伤害提高50%；原受击闪避保留。',effects={regen(15),normal(50)}},
 [412]={name='老君·太清道祖',title='太清化元',skill='太清三焰',target=8,text='普通技能替换为太清三焰：法术攻击随机三个敌人，命中后驱散可驱散增益；按普通实际伤害20%回复生命。原高血增攻保留。',effects={copy(dispel),leech(20)}},
 [413]={name='阎罗·冥府帝君',title='冥判万魂',skill='冥判万魂',target=6,text='普通技能替换为冥判万魂：法术攻击全体，普通技能伤害提高30%。原阵亡诅咒与封印保留。',effects={normal(30)}},
 [414]={name='太乙·救苦天尊',title='九霄雷诏',skill='九霄雷诏',target=8,text='普通技能替换为九霄雷诏：法术攻击随机三个敌人，命中有30%概率附加雷击，基础持续1回合（受原第三阶段雷击强化影响）；必杀原有3回合雷击保留。',effects={{kind='normalLightning',chance=30,duration=1,dispelChance=0}}},
 [415]={name='孔雀·五色圣王',title='五色养灵',text='每轮结束回复自身生命上限20%的生命，普通技能伤害提高50%。原高血减伤保留。',effects={regen(20),normal(50)}},
 [416]={name='燃灯·万法灯祖',title='明灯破障',skill='明灯破障',target=6,text='普通技能替换为明灯破障：法术攻击全体，普通技能伤害提高30%，命中后驱散可驱散增益。原五行阵容护持保留。',effects={normal(30),copy(dispel)}}
}
function X.install(add,consume,skill,C)
 for ch,d in pairs(X.designs)do
  local oldID,newID=21614000+ch,21615000+ch
  local h=assert(card_hero_desc[oldID]);assert(h.MaxLevel==105 and h.NextID==0,'新增进化原型不匹配')
  local sid=d.skill and 11800000+ch or nil
  if sid then
   skill(h.NormalSkillID,sid,d.skill,d.text)
   local sk=card_active_skill_desc[sid];sk.TargetLogic=d.target
   -- Character role is specified explicitly; never guess damage type from a name.
   sk.Effect=(ch>=401 and ch~=404)and 2 or 0
  end
  add(oldID,newID,d.name,sid);consume(oldID)
  local e=assert(C.data[ch]);local stage=assert(e.stages[4])
  assert(not stage.available and #e.evolvedIDs==0,'原有进化不得重写')
  stage.effects=copy(d.effects)
  if sid then table.insert(stage.effects,1,{kind='normalSwitch'})end
  local text='佛法十三重开启进化【'..d.name..'】，等级上限120级。【'..d.title..'】'..d.text
  stage.text=text;stage.available=true;stage.unavailable='';e.evolvedIDs={newID}
  fofa_desc[ch].LevelEffectDesc[4]=text
  card_hero_desc[newID].Desc=text
 end
end
return X
