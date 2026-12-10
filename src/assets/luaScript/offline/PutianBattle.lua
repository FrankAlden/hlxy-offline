-- A fresh native-skill battle from frozen, cultivation-free registration data.
local B = {}
local Rules = require('offline/PutianRules')
local Tasks = require('offline/Tasks')
local Skills = require('offline/BattleSkills')
local Effects = require('offline/TrumpEffects')

function B.battle(left, right, serial, firstCamp)
  Rules.validate(left)
  Rules.validate(right)
  assert(firstCamp==0 or firstCamp==1, '普天同庆先手阵营无效')
  local pb = card_cs_pb
  local allies, enemies = Rules.units(left,0), Rules.units(right,1)
  local seed = (serial*7919+104729)%2147483646+1
  local function random(n)
    seed = seed*48271%2147483647
    return seed%n+1
  end
  local saved = {version=1, round=0, units={}, teamGroupVersion=1,
    normalTargetVersion=require('offline/NormalTargets').version}
  require('offline/BattleSettlement').mark(saved)
  local context = Effects.open(allies,enemies,saved,pb,random,{
    first=true, stage=1, pvp=true, putian=true,
    powerField=Rules.aura(left,0), powerFieldStatic={},
    enemyPowerField=Rules.aura(right,1), enemyPowerFieldStatic={}
  })
  context.damageTotals = {[0]=0,[1]=0}
  local formation = require('offline/BattleFormation')
  local result = {
    type=pb.PK_LADDER, winnerCamp=pb.CAMP_ENEMY, rounds={}, star=0,
    hurtOutput={self=0,enemy=0}, putianRules=Rules.ruleset,
    array={selfArray=formation.presentArray(Effects.initial(allies)),
           enemyArray=formation.presentArray(Effects.initial(enemies))},
    ladder={pvpScore=0,pvpHonour=0,revenge=0}
  }
  local slots = {{},{}}
  for camp, units in ipairs({allies,enemies}) do
    for _, unit in ipairs(units) do slots[camp][unit.pos]=unit end
  end
  for round=1,30 do
    if #Skills.alive(allies)==0 or #Skills.alive(enemies)==0 then break end
    local actions = {}
    local function append(action) if action then actions[#actions+1]=action end end
    local function appendAll(values) for _, action in ipairs(values or {}) do append(action) end end
    appendAll(Effects.beginRound(context))
    for pos=1,6 do
      for turn=0,1 do
        local camp = turn==0 and firstCamp or 1-firstCamp
        local unit = slots[camp+1][pos]
        if unit then
          local own = camp==0 and allies or enemies
          local foe = camp==0 and enemies or allies
          local action, extra = Effects.perform(context,unit,own,foe,round,card_active_skill_desc)
          append(action)
          appendAll(extra)
          require('offline/TrustWork').check('putian-action',true)
        end
      end
    end
    appendAll(Effects.endRound(context))
    if #actions==0 then append(Effects.idle(context)) end
    if #actions>0 then result.rounds[#result.rounds+1]={actions=actions} end
  end
  local won = #Skills.alive(enemies)==0 and #Skills.alive(allies)>0
  result.hurtOutput.self = context.damageTotals[0]
  result.hurtOutput.enemy = context.damageTotals[1]
  if #Skills.alive(allies)>0 and #Skills.alive(enemies)>0 then
    won = firstCamp==1
  end
  result.winnerCamp = won and pb.CAMP_SELF or pb.CAMP_ENEMY
  result.star = won and 3 or 0
  for _, pair in ipairs({{allies,result.array.selfArray},{enemies,result.array.enemyArray}}) do
    local hp = {}
    for _, unit in ipairs(pair[1]) do hp[unit.pos]=unit.hp end
    for _, card in ipairs(pair[2]) do card.lefthp=assert(hp[card.arrayPos]) end
  end
  return result,won
end

return B
