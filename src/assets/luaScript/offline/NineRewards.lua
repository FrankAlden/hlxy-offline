local R={};local E=require('offline/FeatureEconomy')
-- Original 41308101..41308701 description: highest single attempt, not summed damage.
R.tiers={{hurt=6700000,boxes=4,by=500000,crystal=150,contribution=400},
 {hurt=10000000,boxes=6,by=600000,crystal=200,contribution=600},
 {hurt=14000000,boxes=8,by=700000,crystal=250,contribution=800},
 {hurt=17000000,boxes=10,by=800000,crystal=300,contribution=1000},
 {hurt=34000000,boxes=10,by=850000,crystal=400,contribution=1200},
 {hurt=67000000,boxes=12,by=900000,crystal=450,contribution=1500},
 {hurt=134000000,boxes=12,by=1000000,crystal=500,contribution=1800}}
function R.tier(hurt)local n=0;for i,d in ipairs(R.tiers)do if hurt>=d.hurt then n=i end end;return n end
function R.damage(result)
 local p=card_cs_pb;local hurt=0
 for _,round in ipairs(result.rounds or {})do for _,action in ipairs(round.actions or {})do
  for _,target in ipairs(action.targets or {})do if target.camp==1 then
   for _,effect in ipairs(target.effects or {})do
    if effect.type==p.HURT or effect.type==p.HURT_CRIT then hurt=hurt+math.max(0,effect.val)
    elseif effect.type==p.AUTOHEAL and effect.val<0 then hurt=hurt-effect.val end
   end
  end end
 end end
 return hurt
end
function R.pay(O,v)
 local paid=v.damageTier or 0;assert(E.uint(paid)and paid<=#R.tiers,'伤害奖励档位存档无效')
 local target=R.tier(v.best);local out={boxes=0,by=0,crystal=0,contribution=0,tier=target}
 if target<=paid then return out end
 local a=R.tiers[paid]or {boxes=0,by=0,crystal=0,contribution=0};local b=R.tiers[target]
 for _,k in ipairs({'boxes','by','crystal','contribution'})do out[k]=b[k]-a[k]end
 local g=require('offline/LocalGuild').ensure(O)
 local boxes=(O.state.role.boxNum or 0)+out.boxes
 assert(E.uint(boxes)and E.uint(g.usable+out.contribution)and E.uint(g.contribution+out.contribution),'九天奖励超出范围')
 E.money(O.state,'by',out.by);O.state.role.boxNum=boxes
 for _,id in ipairs({66000002,66000003})do
  E.score(O.state,id,out.crystal)
  O.emit(O.response(card_cs_pb.SCORE_CHG,'cardChg',{scoreID=id,scoreValue=O.state.scores[tostring(id)]}))
 end
 g.usable=g.usable+out.contribution;g.contribution=g.contribution+out.contribution;g.revision=g.revision+1
 v.damageTier=target;O.save();O.property();return out
end
function R.pool()
 require('restable/card_scoredesc');local best=-1;local pool={}
 for id,d in pairs(card_scoredesc)do if d.Type==4 and d.ArmType>=1 and d.ArmType<=6 and d.AuctionLimit>0 then
  if d.Color>best then best=d.Color;pool={}end
  if d.Color==best then pool[#pool+1]=id end
 end end
 table.sort(pool);assert(#pool>0,'高阶成品装备奖池为空');return pool
end
function R.open(O,req)
 local p=card_cs_pb;local q=req.msg2s.cardMisc
 assert(q.openBox.pointType==0,'此入口仅支持赐福宝箱，不是符文宝箱')
 assert(q.openBox.isAllOpen==0 or q.openBox.isAllOpen==1,'开箱数量类型无效')
 E.run(O,req,function()
  local count=O.state.role.boxNum or 0;assert(E.uint(count)and count>0,'没有赐福宝箱')
  local n=q.openBox.isAllOpen==1 and math.min(10,count)or 1
  O.state.missionAwards=O.state.missionAwards or {points={}}
  E.money(O.state,'tb',50*n);E.money(O.state,'by',100000*n);E.point(O.state,p.POINTS_NIMBUS,50*n)
  local pool=R.pool();local awards={};local s=O.state
  for i=1,n do
   s.nineBoxSeed=(s.nineBoxSeed or 1187919)*48271%2147483647
   local id=pool[s.nineBoxSeed%#pool+1];E.score(s,id,1);awards[id]=(awards[id]or 0)+1
  end
  local items={};for _,id in ipairs(pool)do if awards[id]then items[#items+1]={scoreID=id,value=awards[id]}end end
  O.state.role.boxNum=count-n
  return {type=p.MISC,field='cardMisc',payload={cmd=p.OPENBOX,openBox={awards={by=100000*n,tb=50*n,exp=0,
   cards={list={}},jifen={jifenIDs=items},points={points={{type=p.POINTS_NIMBUS,value=50*n}}}}}},messages=O.propertyMessages(O.state.role)}
 end)
end
return R
