-- v77 isolated rune RNG: one state + counter, never an append-only roll log.
-- All missing rates are guarded by an explicit approval flag in RuneRules.
local N={};local C=require('offline/RuneCatalog');local E=require('offline/FeatureEconomy');local R=require('offline/RuneRules')
local function random(s,max)
 local r=s.runeRandom
 if not r then r={version=1,state=271828,draws=0};s.runeRandom=r end
 assert(r.version==1 and E.uint(r.state)and r.state>0 and r.state<2147483647 and E.uint(r.draws),'符文随机记录无效')
 r.state=r.state*48271%2147483647;r.draws=r.draws+1;assert(E.uint(r.draws),'符文随机计数超限')
 return r.state%max+1
end
local stonePrice=1500
local function levelPlan(s,v,ceiling,allowGold)
 local stone=s.scores[tostring(card_cs_pb.RUNE_STONE_ID)]or 0
 local budget=stone+(allowGold and math.floor(s.role.by/stonePrice)or 0)
 local cost,level=0,v.level
 while level<ceiling do
  local row=assert(rune_lvup[level],'符文升级费用缺失')
  assert(E.uint(row.RuneStone),'符文升级费用无效')
  if cost+row.RuneStone>budget then break end
  cost=cost+row.RuneStone
  level=level+1
 end
 stone=math.min(stone,cost)
 local gold=(cost-stone)*stonePrice
 return {from=v.level,to=level,stone=stone,gold=gold,allowGold=allowGold==true,
  signature=table.concat({v.instID,v.resID,v.level,level,stone,gold,allowGold and 1 or 0},':')}
end

function N.maxPlan(s,v,allowGold)
 local d=C.get(v.resID)
 if d.CanLvup~=1 or d.Feature==0 then return nil,'该符文无法升级' end
 if v.level>=d.LevelMax then return nil,'符文已到当前阶级上限' end
 local plan=levelPlan(s,v,d.LevelMax,allowGold)
 if plan.to==plan.from then
  return nil,allowGold and '符文石和金币不足' or '可用符文石不足'
 end
 return plan
end

function N.apply(s,cmd,q,v,batch)
 assert(R.confirmed==true and R.version==1,'符文培养公式尚未确认，未消耗资源')
 assert(R.ordinaryGrowth=='stage_linear'and R.upclass=='add_uniform_on_failure','未实现的符文培养策略')
 local p=card_cs_pb;local d=C.get(v.resID)
 if cmd==p.RUNE_LVUP then
  assert(d.CanLvup==1 and d.Feature~=0,'符文无法升级');local n=q.upLevel.upLevel
  assert(E.uint(n)and n>=1 and (batch or n<=10)and v.level+n<=d.LevelMax,'符文升级次数或等级上限无效')
  local plan=levelPlan(s,v,v.level+n,not batch or batch.allowGold)
  assert(plan.to==v.level+n,'符文石或金币不足')
  assert(not batch or plan.signature==batch.signature,'符文等级或材料已变化，请重新升级')
  E.score(s,p.RUNE_STONE_ID,-plan.stone)
  E.money(s,'by',-plan.gold)
  v.level=plan.to
  v.attrValue=(v.attrValue or 0)+d.AttrGrow*n
  return{}
 elseif cmd==p.RUNE_UPCLASS then
  assert(d.Feature==0 or(v.attrValue or 0)==d.AttrGrow*v.level,'旧符文属性与精炼换算不一致，保留原值，未消耗')
  local next=C.get(d.NextID);assert(v.level>=next.LevelMin,'符文等级未达到精炼要求')
  local rule=assert(rune_upclass[d.Stage],'精炼配置缺失');E.score(s,p.RUNE_FAIRY_ID,-rule.RuneFairy)
  local chance=v.upgradeProb or 0;if chance==0 then chance=rule.RaiseProbMin end
  local success=chance>=10000 or random(s,10000)<=chance
  if success then
   v.resID=next.ID;v.attrType=next.AttrType;v.attrValue=next.AttrGrow*v.level
   v.upgradeProb=rune_upclass[next.Stage]and rune_upclass[next.Stage].RaiseProbMin or 0
  else v.upgradeProb=math.min(10000,chance+rule.OnceProbMin+random(s,rule.OnceProbMax-rule.OnceProbMin+1)-1)end
  return{}
 elseif cmd==p.RUNE_LEARN_REFRESH then
  assert(d.CanLearn==1 and d.Stage>=3,'绿色以上且可洗练的符文才能洗练')
  local kind,n=q.learnRefresh.learnType,q.learnRefresh.num
  assert(n==1 or n==10 or n==20,'洗练批次不符合原界面')
  assert(kind==p.RUNE_LEARN_COST_BY or kind==p.RUNE_LEARN_COST_TB or kind==p.RUNE_LEARN_COST_BANGOOD,'洗练类型无效')
  local names={'hp','atk','finalHurt','finalHurtReduce'}
  local caps={p.RUNE_LEARN_HP_MAX,p.RUNE_LEARN_ATK_MAX,p.RUNE_LEARN_HURT_MAX,p.RUNE_LEARN_HURT_REDUCE_MAX}
  local a,b=d.LearnAttrA,d.LearnAttrB;assert(names[a]and names[b]and a~=b,'洗练属性配置无效')
  if kind==p.RUNE_LEARN_COST_BANGOOD then
   assert(n==1,'盘古印每次只可洗练一枚符文')
   local oldA,oldB=v[names[a]]or 0,v[names[b]]or 0
   assert(oldA>=caps[a]and oldB>=caps[b],'两条洗练属性均达到普通上限后才能使用盘古印')
   -- No usage-count cap. Attributes are signed int32 in S2CRuneInst;
   -- reject before charging rather than overflowing the saved/protocol value.
   local nextA,nextB=oldA+caps[a],oldB+caps[b]
   assert(E.uint(oldA)and E.uint(oldB)and nextA<=2147483647 and nextB<=2147483647,'符文属性已达到安全数值范围，未消耗盘古印')
   E.score(s,p.RUNE_BANGOOD_ID,-p.RUNE_LEARN_COST_BANGOOD_NUM)
   v[names[a]],v[names[b]]=nextA,nextB
   return{learnRefresh={learnType=kind,rune={type=q.learnRefresh.rune.type,runeID=v.instID,characterID=q.learnRefresh.rune.characterID},
    learnAttrA=v[names[a]]-oldA,learnAttrB=v[names[b]]-oldB,num=1}}
  end
  assert((v[names[a]]or 0)<caps[a]or(v[names[b]]or 0)<caps[b],'洗练属性已满')
  local min=kind==p.RUNE_LEARN_COST_BY and R.learnGoldMin or R.learnDiamondMin
  local max=kind==p.RUNE_LEARN_COST_BY and R.learnGoldMax or R.learnDiamondMax
  assert(E.uint(min)and min>0 and E.uint(max)and max>=min,'洗练参数无效')
  local done,ga,gb=0,0,0
  for i=1,n do
   if(v[names[a]]or 0)>=caps[a]and(v[names[b]]or 0)>=caps[b]then break end
   E.money(s,kind==p.RUNE_LEARN_COST_BY and 'by'or'tb',-(kind==p.RUNE_LEARN_COST_BY and p.RUNE_LEARN_COST_BY_NUM or p.RUNE_LEARN_COST_TB_NUM))
   for j,k in ipairs({a,b})do local old=v[names[k]]or 0
    local delta=(min+random(s,max-min+1)-1)*(k==1 and 2 or 1)
    if old<caps[k]then v[names[k]]=math.min(caps[k],old+delta)else v[names[k]]=old end
    if j==1 then ga=ga+v[names[k]]-old else gb=gb+v[names[k]]-old end
   end
   done=done+1
  end
  return{learnRefresh={learnType=kind,rune={type=q.learnRefresh.rune.type,runeID=v.instID,characterID=q.learnRefresh.rune.characterID},learnAttrA=ga,learnAttrB=gb,num=done}}
 end
 error('不支持此符文培养操作')
end
return N
