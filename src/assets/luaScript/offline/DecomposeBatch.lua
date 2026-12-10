-- Immutable review + one original DECOMPOSE envelope; atomic local transaction.
local B={order={'purple','goldPurple','god','peach'},labels={purple='紫卡',goldPurple='金边紫卡',god='神卡',peach='高级桃子'}}
local D=require('offline/CardDecompose');local T=require('offline/Tasks');local A=require('offline/CardActions')
local bindings=setmetatable({},{__mode='k'})
local function kind(c)
 local h=card_hero_desc[c.resID];if not D.allowed(h)then return end
 if require('offline/GodDecompose').handles(h)then return 'god'end
 return h.Type==require('offline/CardKinds').types.Exp and'peach'or(h.HasGoldenBox==1 and'goldPurple'or'purple')
end
local function proxy(O)
 local sim={state={role=T.clone(O.state.role),team=O.state.team,leader=O.state.leader,cards=O.state.cards,warehouse=O.state.warehouse}}
 for _,name in ipairs({'card','response','propertyMessages','isCardLocked','isCardInOtherTeam'})do sim[name]=O[name]end
 return sim
end
local function quote(O,ids,strict)
 local sim=proxy(O);local ctx=D.context(O);local score=O.state.scores[tostring(D.scoreID)]or 0
 local high=require('offline/CardInstances').highWater(O.state)
 local result={ids={},rows={},count=0,by=0,tb=0,score=0,returned=0,skipped=0,review={}}
 for _,id in ipairs(ids)do
  local q={cardInstID=id,decomposeType=1};local ok,plan=pcall(function()
   local plan=D.plan(sim,q,ctx);local d=plan.recipe;local returned=0
   for _,out in ipairs(d.CardList)do returned=returned+out.NewNum end
   assert(score+d.ScoreNum<=4294967295,'万能碎片数量超出原协议范围')
   assert(high+returned<4294967296,'卡牌编号已超出原协议范围')
   return plan
  end)
  if ok then
   local d=plan.recipe;local c=plan.card
   local row={id=id,resID=c.resID,level=c.level,xp=c.xp or 0,by=d.CostBy,tb=d.CostTB,score=d.ScoreNum,returned=0}
   for _,v in ipairs(d.CardList)do row.returned=row.returned+v.NewNum end
   sim.state.role.by=sim.state.role.by-d.CostBy;sim.state.role.tb=sim.state.role.tb-d.CostTB
   D.advance(ctx,plan);score=score+d.ScoreNum;high=high+row.returned
   result.ids[#result.ids+1]=id;result.rows[#result.rows+1]=row;result.review[id]=row
   result.count=result.count+1;result.by=result.by+d.CostBy;result.tb=result.tb+d.CostTB;result.score=result.score+d.ScoreNum;result.returned=result.returned+row.returned
  else
   if strict then error(plan)end;result.skipped=result.skipped+1
  end
 end
 return result
end
function B.scan(O,choice)
 choice=choice or{};for k,v in pairs(choice)do assert(B.labels[k]and type(v)=='boolean','拆解筛选条件无效')end
 local counts={purple=0,goldPurple=0,god=0,peach=0};local ids={};local ctx=A.saleContext(O);local plans=D.context(O)
 for _,c in ipairs(O.state.cards)do
  local k=kind(c)
  if k and A.eligible(O,c.instID,nil,ctx)and pcall(D.plan,O,{cardInstID=c.instID,decomposeType=1},plans)then
   counts[k]=counts[k]+1;if choice[k]then ids[#ids+1]=c.instID end
  end
 end
 table.sort(ids);local result=quote(O,ids,false);result.counts=counts;return result
end
-- Re-quote only the explicitly selected original instances; never add new cards.
function B.select(O,ids,selected)
 local wanted,seen={},{};local ctx=A.saleContext(O)
 for _,id in ipairs(ids)do
  assert(not seen[id],'拆解清单中卡牌重复');seen[id]=true
  if selected[id]then A.requireCard(O,id,nil,ctx);wanted[#wanted+1]=id end
 end
 return quote(O,wanted,false)
end
function B.bind(O,req,review)
 assert(review.count>0,'没有符合条件的可拆解卡牌')
 local copy=T.clone(review)
 local serial=(O.state.decomposition.batchSerial or 0)+1
 bindings[req]={serial=serial,review=copy,key=table.concat(copy.ids,',')}
end
function B.handles(req)return bindings[req]~=nil end
function B.execute(O,req)
 local b=assert(bindings[req]);local last=O.state.decomposition.lastBatch
 if last and b.serial<=last.serial then assert(b.serial==last.serial and b.key==last.key,'批量拆解请求已过期');return end
 assert(b.serial==(O.state.decomposition.batchSerial or 0)+1,'批量拆解序号过期')
 assert(req.msg2s.decompose.cardInstID==b.review.ids[1]and req.msg2s.decompose.decomposeType==1,'批量拆解内容已改变')
 local ctx=A.saleContext(O);for _,id in ipairs(b.review.ids)do A.requireCard(O,id,nil,ctx)end
 local current=quote(O,b.review.ids,true)
 assert(current.count==b.review.count and current.by==b.review.by and current.tb==b.review.tb and current.score==b.review.score and current.returned==b.review.returned,'拆解消耗或回报已改变，请重新筛选')
 for _,row in ipairs(current.rows)do local before=b.review.review[row.id]
  assert(before and before.resID==row.resID and before.level==row.level and before.xp==row.xp,'卡牌状态已改变，请重新筛选')
 end
 local execution=D.context(O)
 for i,id in ipairs(current.ids)do
  D.execute(O,{cardInstID=id,decomposeType=1},{serial=b.serial,last=i==#current.ids,count=current.count,by=current.by,tb=current.tb,score=current.score,returned=current.returned},execution)
 end
 for _,location in ipairs({'cards','warehouse'})do
  local kept={};for _,c in ipairs(O.state[location])do if not execution.removed[c.instID]then kept[#kept+1]=c end end;O.state[location]=kept
 end
 O.state.decomposition.batchSerial=b.serial;O.state.decomposition.lastBatch={serial=b.serial,key=b.key,count=current.count}
 O.save()
end
function B.request(O,review)
 local req=card_cs_pb.CltPkgBody();req.msg2s.type=card_cs_pb.DECOMPOSE
 req.msg2s.decompose.cardInstID=review.ids[1];req.msg2s.decompose.decomposeType=1
 B.bind(O,req,review);return NetEngine:SendMsgToSvr(req)
end
return B
