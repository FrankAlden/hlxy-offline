-- COMPOSE (33), not DECOMPOSE (34) or UPCLASS. All balances are CardScore.
local C={peaches={[63439011]=true,[63449011]=true}}
local E=require('offline/FeatureEconomy')
require('restable/card_compose');require('restable/card_scoredesc');require('restable/card_hardcode_option')
function C.count(role,id)
  for _,v in ipairs(role.compose or {})do if v.id==id then return v.num end end;return 0
end
local function setCount(role,id,n)
  role.compose=role.compose or {}
  for _,v in ipairs(role.compose)do if v.id==id then v.num=n;return end end
  role.compose[#role.compose+1]={id=id,num=n}
end
function C.plan(O,q)
  local p=card_cs_pb;local s=O.state;local r=s.role;local direct=card_compose[q.ID]
  local d=card_scoredesc[q.ID];local n=q.count -- Original optional protobuf default is 1.
  E.count(n);assert(n==1 or C.peaches[q.ID],'原界面仅支持三千年/六千年蟠桃批量合成')
  assert(E.uint(q.num)and E.uint(q.numReplacer),'合成材料数量无效')
  local id,costBy,costTb,normal,replacer,count
  if direct then
    count=C.count(r,q.ID);assert(count<p.COMPOSE_LIMIT,'该角色合成次数已达原上限')
    assert(n==1,'该角色不支持批量合成')
    id=q.ID;costBy=direct.By;costTb=direct.Tb;normal=0;replacer=direct.Num[count%p.COMPOSE_PERIOD+1]
  elseif q.ID==p.FRACTION_RULAI_ID then
    count=r.rulaiComposeNum or 0;assert(count<p.COMPOSE_LIMIT,'如来合成次数已达原上限')
    assert(n==1 and d and d.HeroID>0,'如来配方无效')
    id=d.HeroID;costBy=d.ComposeBy;costTb=0;normal=0
    replacer=card_hardcode_option[p.RULAI_COMPOSE].Value[count%p.COMPOSE_PERIOD+1]
  else
    assert(d and d.Type==2 and d.HeroID>0 and d.ComposeNum>0 and card_hero_desc[d.HeroID],'该道具不是可合成的角色专属碎片')
    id=d.HeroID;normal=q.num;replacer=q.numReplacer
    assert(normal+replacer==d.ComposeNum*n,'合成材料总数不符合原配方')
    if not C.peaches[q.ID]then
      local vip=assert(card_vip_desc[r.vipLevel]);assert(replacer<=math.floor(d.ComposeNum*vip.ReplacerLimit/100),'万能碎片超过当前VIP替代上限')
    end
    costBy=d.ComposeBy*n;costTb=0
    if not C.peaches[q.ID]and replacer>d.ComposeNum*0.5 then
      costTb=math.max(1,math.floor(replacer-d.ComposeNum*0.5))*card_hardcode_option[1].Value[1]
    end
    count=C.count(r,q.ID)
  end
  assert(q.num==normal and q.numReplacer==replacer,'合成提交材料与当前原配方不一致')
  assert(E.uint(costBy)and E.uint(costTb)and E.uint(replacer)and replacer+normal>0,'合成费用配置无效')
  assert((s.scores[tostring(q.ID)]or 0)>=normal,'角色专属碎片不足')
  assert((s.scores[tostring(p.FRACTION_REPLACER_ID)]or 0)>=replacer,'万能碎片不足')
  assert(r.by>=costBy and r.tb>=costTb,'合成金币或钻石不足')
  return {id=id,n=n,by=costBy,tb=costTb,normal=normal,replacer=replacer,count=count+n}
end
function C.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.compose
  E.run(O,req,function()
    local plan=C.plan(O,q);local s=O.state
    E.money(s,'by',-plan.by);E.money(s,'tb',-plan.tb)
    if plan.normal>0 then E.score(s,q.ID,-plan.normal)end
    if plan.replacer>0 then E.score(s,p.FRACTION_REPLACER_ID,-plan.replacer)end
    E.card(O,plan.id,plan.n);setCount(s.role,q.ID,plan.count)
    if q.ID==p.FRACTION_RULAI_ID then s.role.rulaiComposeNum=plan.count end
    return {type=p.COMPOSE,field='compose',payload={err=0,ID=q.ID,num=plan.count,rulaiComposeNum=s.role.rulaiComposeNum or 0}}
  end)
end
return C
