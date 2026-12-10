-- Real PRACTICE mutations share the existing single request transaction/receipt.
local P={version=1};local C=require('offline/PracticeConfig')
local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
local D=require('offline/PracticeData')
function P.validate(s)
 C.levels(s)
 local l=s.practiceOffline
 if l then assert(l.version==P.version and E.uint(l.day)and E.uint(l.bought),'神通购买计数无效，未重置')end
end
function P.refresh(O)
 P.validate(O.state)
 local l=O.state.practiceOffline
 if l and T.day(T.now(O))>l.day then l.day=T.day(T.now(O));l.bought=0;return true end
 return false
end
function P.counter(O)
 P.validate(O.state)
 return {ID=card_cs_pb.COUNTER_PRACTICE_BUY,val=O.state.practiceOffline and O.state.practiceOffline.bought or 0,max=card_cs_pb.PRAC_BUY_NUM_DAILY}
end
function P.quote(bought,n)
 assert(E.uint(bought)and E.uint(n)and n>0 and bought+n<=card_cs_pb.PRAC_BUY_NUM_DAILY,'今日神通购买次数不足')
 local cost,gain=0,0
 for i=bought+1,bought+n do local d=assert(D.prices[i],'神通购买价格缺失')
  assert(E.uint(d.tb)and d.tb>0 and E.uint(d.prac)and d.prac>0,'神通购买价格或收益配置无效')
  cost=cost+d.tb;gain=gain+d.prac
 end
 return cost,gain
end
local function upgrade(O,r)
 local s=O.state;local levels=C.levels(s);local which=C.next(levels)
 assert(r.prac_value==which,'神通修炼顺序已变化，请刷新后重试')
 assert(E.uint(r.prac_times)and r.prac_times>=1 and r.prac_times<=10,'神通修炼次数须为1至10')
 local cost,points=0,0
 for j=1,r.prac_times do
  local i=C.next(levels);local lv=levels[i]
  assert(lv<card_cs_pb.PRAC_OPEN_PRACTICE_LV,'神通已达原修炼上限')
  local d=C.row(i,lv);C.row(i,lv+1)
  cost=cost+d.Money;points=points+d.PracticeCost;levels[i]=lv+1
 end
 E.money(s,'by',-cost);E.point(s,card_cs_pb.POINTS_PRACTICE,-points)
 s.practice=s.practice or {}
 for i,k in ipairs(C.fields)do s.practice[k]=levels[i]end
 return C.wire(s)
end
local function exchange(O,q)
 local s=O.state;local p=card_cs_pb
 assert(s.role.level>=p.PRAC_EXCHG_LV,'神通装备兑换尚未达到开放等级')
 local all=q.cmd==p.PRAC_EXCHG_BATCH;local totals,count,changes=0,0,{}
 local category=all and q.exchgbatch.exchgtype
 if all then assert(category==p.ARM_TOTAL or category==p.ARM_FRAG,'神通批量兑换类型无效')
 else assert(E.uint(q.exchg.num)and q.exchg.num>0,'神通兑换数量无效')end
 for _,d in ipairs(C.exchangePool())do
  if (all and d.part==(category==p.ARM_FRAG))or(not all and d.id==q.exchg.scoreid)then
   local have=s.scores[tostring(d.id)]or 0;assert(E.uint(have),'装备库存无效')
   local n=all and have or q.exchg.num
   assert(n<=have,'装备库存不足')
   if n>0 then totals=totals+n*d.value;count=count+n;changes[#changes+1]={id=d.id,n=n}end
  end
 end
 assert(count>0,'没有可兑换的装备或碎片');assert(E.uint(totals)and E.uint(count),'兑换总量超出协议范围')
 for _,d in ipairs(changes)do E.score(s,d.id,-d.n)end
 E.point(s,p.POINTS_PRACTICE,totals)
 if all then return {exchgtype=category,num=count,socres=totals}end
end
function P.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.practice
 local scope={scoreIDs={},pointIDs={p.POINTS_PRACTICE}}
 if q.cmd==p.PRAC_EXCHG then scope.scoreIDs[1]=q.exchg.scoreid
 elseif q.cmd==p.PRAC_EXCHG_BATCH then
  for _,d in ipairs(C.exchangePool())do if d.part==(q.exchgbatch.exchgtype==p.ARM_FRAG)then scope.scoreIDs[#scope.scoreIDs+1]=d.id end end
 end
 E.run(O,req,function()
  local s=O.state;P.validate(s);assert(s.role.level>=p.PRAC_OPEN_LV,'神通尚未达到开放等级')
  local payload={cmd=q.cmd};local messages={}
  if q.cmd==p.PRAC_UPGRADE then
   assert(q:HasField('upgrade'),'神通修炼参数缺失');payload.upgrade=upgrade(O,q.upgrade)
  elseif q.cmd==p.PRAC_BUY then
   local count=q.buyCount;local l=s.practiceOffline
   if not l then l={version=P.version,day=T.day(T.now(O)),bought=0};s.practiceOffline=l end
   local cost,gain=P.quote(l.bought,count)
   E.money(s,'tb',-cost);E.point(s,p.POINTS_PRACTICE,gain);l.bought=l.bought+count
   messages[#messages+1]=O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,counters={item={P.counter(O)}}})
  elseif q.cmd==p.PRAC_EXCHG or q.cmd==p.PRAC_EXCHG_BATCH then
   assert(q:HasField(q.cmd==p.PRAC_EXCHG and 'exchg'or 'exchgbatch'),'神通兑换参数缺失')
   payload.exchgbatch=exchange(O,q)
  elseif q.cmd==p.PRAC_BUY10 then error('本地没有已开启且可核实的神通十连活动，未扣费')
  else error('此神通操作尚未支持，未扣费')end
  return {type=p.PRACTICE,field='practice',payload=payload,messages=messages,event=q.cmd==p.PRAC_BUY and {kind='buyPractice',count=q.buyCount}or nil}
 end,scope)
end
return P
