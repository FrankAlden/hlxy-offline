local D={id=21615213,normal=11100257,ultimate=11721311}
local prior

function D.install(skill,catalog,copy)
 local hero=assert(card_hero_desc[D.id])
 prior={InitHP=hero.InitHP,HPGrow=hero.HPGrow,InitAtk=hero.InitAtk,AtkGrow=hero.AtkGrow}
 catalog.legacyEvolution[213]=copy(catalog.data[213])
 hero.Name='地藏王·业海慈尊'
 hero.Desc='佛法十四重后由满阶地藏王菩萨进化。普攻业海冰锥，必杀慈航普度。等级上限120。'
 hero.InitHP,hero.HPGrow=12000,560000
 hero.InitAtk,hero.AtkGrow=3600,180000
 hero.FofaNormalSkillID=D.normal

 skill(11100241,D.normal,'业海冰锥','法术攻击三名随机敌人，驱散可驱散的增益。每个命中目标有60%概率获得业障，伤害降低10%、治疗量降低20%，持续1回合。')
 card_active_skill_desc[D.normal].TargetLogic=8
 skill(11221301,D.ultimate,'慈航普度','治疗生命比例最低的三名队友，每人净化一个可驱散的负面效果。附加持续2回合的水盾，吸收上限为地藏王攻击力的150%，吸收的技能伤害转为治疗。')
 local ulti=card_active_skill_desc[D.ultimate]
 ulti.TargetLogic=5
 ulti.UltiSkillRound,ulti.UltiSkillPeriod=2,3
 ulti.LogicDesc='第2回合释放，冷却3回合'

 require('restable/card_buff_desc')
 local buff=1130
 assert(not card_buff_desc[buff],'业障状态配置编号冲突')
 card_buff_desc[buff]={ID=buff,Desc='业障',IsDeadKeep=0,ResistType=0,EffectID=0,IconID=20,IsDisplay=1}
 local stage=catalog.data[213].stages[4]
 stage.unlock=14
 stage.effects={{kind='normalSwitch'}}
 stage.text='佛法十四重开启进化【地藏王·业海慈尊】。'..card_active_skill_desc[D.normal].Desc..
  ' '..ulti.Desc
 fofa_desc[213].EffectActiveID[4]=14
 fofa_desc[213].LevelEffectDesc[4]=stage.text
end

local function oldTrained(value,level,initial,growth)
 local cap=math.floor(initial+level*growth/1000)
 local minimum=math.floor(initial+105*growth/1000)+(level-105)*math.floor(growth/1000)
 return value>=minimum and value<=cap
end

function D.migrate(state)
 local changed=false
 local hero=card_hero_desc[D.id]
 for _,cards in ipairs({state.cards or {},state.warehouse or {}})do
  for _,card in ipairs(cards)do
   if card.resID==D.id then
    local level=card.level
    if level>=105 and oldTrained(card.hp,level,prior.InitHP,prior.HPGrow)
      and oldTrained(card.atk,level,prior.InitAtk,prior.AtkGrow)then
     card.hp=math.floor(hero.InitHP+level*hero.HPGrow/1000)
     card.atk=math.floor(hero.InitAtk+level*hero.AtkGrow/1000)
     changed=true
    elseif card.hp==math.floor(prior.InitHP+(level-1)*prior.HPGrow/10000)
      and card.atk==math.floor(prior.InitAtk+(level-1)*prior.AtkGrow/10000)then
     card.hp=math.floor(hero.InitHP+(level-1)*hero.HPGrow/10000)
     card.atk=math.floor(hero.InitAtk+(level-1)*hero.AtkGrow/10000)
     changed=true
    end
   end
  end
 end
 return changed
end

return D
