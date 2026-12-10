-- Account candidate and instance-owned learned slots are separate records.
local A={version=1};local R=require('offline/PowerFieldRules')
local function E()return require('offline/FeatureEconomy')end
local function T()return require('offline/Tasks')end
local function tables()require('restable/card_leader_skill_desc');require('restable/card_counter')end
function A.cardView(c)
 return require('offline/PowerFieldPolicy').cardView(c)
end
function A.loginCards(cards)
 local out=T().clone(cards or {})
 for _,c in ipairs(out)do local v=A.cardView(c)
  if v.legacyDefault or v.legacyPointer then c.skillList=v.skillList;c.activeSkillPos=v.activeSkillPos end
 end;return out
end
local function period(now)return math.floor((now+8*3600-R.resetHourBeijing*3600)/86400)end
function A.refresh(O)
 tables();local now=math.floor(T().now(O));local s=O.state;local a=s.powerField
 if not a then
  local old=s.skill or {};assert(E().uint(old.count or 0)and E().uint(old.diceSkill or 0)and((old.diceSkill or 0)==0 or card_leader_skill_desc[old.diceSkill]),'旧气场候选无法确认，已保留记录')
  -- No past free uses or draws are inferred from inventory or team members.
  local used=0;for _,v in ipairs(s.cardCounter and s.cardCounter.item or {})do if v.ID==card_cs_pb.COUNTER_SKILLDICE then
   assert(E().uint(v.val),'旧气场免费计数无效');used=v.val
  end end
  a={version=1,revision=1,candidate=old.diceSkill or 0,count=old.count or 0,used=used,period=period(now),at=now,
   seed=((s.role.gid and s.role.gid.low or 1)*7919+361927)% (R.modulus-1)+1,draws=0}
  s.powerField=a;return true
 end
 assert(a.version==1 and E().uint(a.revision)and E().uint(a.candidate)and(a.candidate==0 or card_leader_skill_desc[a.candidate])
  and E().uint(a.count)and E().uint(a.used)and E().uint(a.draws)and E().uint(a.period)and E().uint(a.at)
  and E().uint(a.seed)and a.seed>0 and a.seed<R.modulus,'气场存档无效，不能初始化覆盖')
 now=math.max(a.at,now)
 if period(now)>a.period then a.period=period(now);a.at=now;a.used=0;a.revision=a.revision+1;return true end
 return false
end
function A.counter(O)
 tables();local a=O.state.powerField;local limit=assert(card_counter[card_cs_pb.COUNTER_SKILLDICE]).Limit
 return {ID=card_cs_pb.COUNTER_SKILLDICE,val=math.min(a.used,limit),max=limit}
end
function A.login(O)local a=O.state.powerField;return {diceSkill=a.candidate,count=a.count}end
local cachedPool
function A.pool()
 if cachedPool then return cachedPool end
 tables();local out={{},{},{},{},{}}
 for id,d in pairs(card_leader_skill_desc)do if d.IsForbidReplace==0 and d.Effect~=14 and d.Level==5 and d.TargetProf==0 then
  assert(out[d.Level],'常规气场等级没有已确认概率');out[d.Level][#out[d.Level]+1]=id
 end end
 for _,v in ipairs(out)do table.sort(v)end;assert(#out[5]>0,'全体宗师气场候选为空');cachedPool=out;return out
end
function A.next(seed,n)
 assert(E().uint(n)and n>0 and n<R.modulus,'气场抽样范围无效')
 local limit=math.floor((R.modulus-1)/n)*n;local steps=0
 repeat seed=seed*R.multiplier%R.modulus;steps=steps+1 until seed-1<limit
 return seed,(seed-1)%n+1,steps
end
function A.draw(seed)
 assert(R.confirmed,'气场离线概率尚待确认')
 local pool=A.pool()[5];local roll,n;seed,roll,n=A.next(seed,#pool);return pool[roll],seed,n
end
function A.binding(O,req)
 local a=O.state.powerField;local q=req.msg2s.skillLearn;local f=q.cmd==card_cs_pb.SKILL_STUDY and q.learn or(q.cmd==card_cs_pb.SKILL_REPLACE and q.replace or q.active)
 local c=O.find(f.instID);return a and a.revision,c and T().clone(A.cardView(c))
end
function A.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.skillLearn
 E().run(O,req,function(binding)
  local s=O.state;local a=s.powerField
  assert(s.role.level>=R.minimumLevel,'气场需玩家20级开放')
  assert(binding.powerFieldRevision==a.revision,'气场候选或槽位已更新，请重新操作')
  local out={cmd=q.cmd}
  if q.cmd==p.SKILL_DICE then
   assert(q:HasField('diceOldSkill')and q.diceOldSkill==a.candidate,'待学习气场已改变，请重新刷新')
   local count=A.counter(O);local cost=a.used<count.max and 0 or R.paidPrice
   E().money(s,'tb',-cost);local id,seed,draws=A.draw(a.seed)
   a.candidate=id;a.seed=seed;a.draws=a.draws+draws;a.count=a.count+1;a.used=a.used+1
   out.diceInfo={newLeaderSkillID=id,todayTimes=math.max(0,count.max-a.used),count=a.count}
  else
   local name=({[p.SKILL_STUDY]='learn',[p.SKILL_REPLACE]='replace',[p.SKILL_ACTIVE]='active'})[q.cmd]
   assert(name and q:HasField(name),'气场请求不合法');local r=q[name]
   local c=assert(O.find(r.instID),'气场目标不在卡牌背包');local v=A.cardView(c)
   assert(r:HasField('pos')and E().uint(r.pos)and r.pos<R.slots and r.pos<card_hero_desc[c.resID].MaxSkill,'气场槽位无效')
   assert(#v.skillList<=R.slots,'旧气场槽位无法确认，已保留原记录')
   for _,id in ipairs(v.skillList)do assert(id==0 or card_leader_skill_desc[id],'旧气场记录无法确认')end
   local id=v.skillList[r.pos+1]or 0
   if q.cmd==p.SKILL_ACTIVE then assert(id>0,'未学习的槽位不能激活')
   else
    assert(a.candidate>0 and card_leader_skill_desc[a.candidate],'没有真实待学习气场')
    if q.cmd==p.SKILL_STUDY then assert(id==0,'此槽位已有气场，须使用替换入口')
    else assert(id>0 and card_leader_skill_desc[id].IsForbidReplace==0,'此气场禁止替换')end
    id=a.candidate;a.candidate=0
    for pos=1,r.pos+1 do v.skillList[pos]=v.skillList[pos]or 0 end;v.skillList[r.pos+1]=id
   end
   if not v.consistent or v.legacyDefault or v.legacyPointer or v.legacySelected then
    a.legacy=a.legacy or {};a.legacy[tostring(c.instID)]=a.legacy[tostring(c.instID)]or {leaderSkillID=c.leaderSkillID,skillList=T().clone(c.skillList),activeSkillPos=c.activeSkillPos}
   end
   c.skillList=v.skillList;c.leaderSkillID=id;c.activeSkillPos=r.pos
   out[name]={instID=c.instID,newLeaderSkillID=id,activePos=r.pos,skillList=T().clone(c.skillList)}
  end
  a.revision=a.revision+1;a.at=math.max(a.at,math.floor(T().now(O)))
  assert(E().uint(a.count)and E().uint(a.used)and E().uint(a.revision)and E().uint(a.draws),'气场计数超出协议范围')
  return {type=p.SKILL_LEARN,field='skillLearn',payload=out}
 end)
end
-- Only actual transaction replies may mutate the aura model. Native offline
-- transport passes marked objects; reconstructed/stale packets lack a receipt.
function A.acceptReply(msg,consumer)
 if msg.eno~=0 then return true end
 if not E().metadata(msg)then return false end
 local q=msg.msg2c.skillLearn;local a=Offline.state.powerField
 if not a then return false end
 if q.cmd==card_cs_pb.SKILL_DICE then
  if q.diceInfo.newLeaderSkillID~=a.candidate or q.diceInfo.count~=a.count then return false end
 else
  local name=({[card_cs_pb.SKILL_STUDY]='learn',[card_cs_pb.SKILL_REPLACE]='replace',[card_cs_pb.SKILL_ACTIVE]='active'})[q.cmd]
  if not name then return false end
  local r=q[name];local c=Offline.find(r.instID)
  if not c or c.leaderSkillID~=r.newLeaderSkillID or c.activeSkillPos~=r.activePos then return false end
  if q.cmd~=card_cs_pb.SKILL_ACTIVE then
   if #c.skillList~=#r.skillList then return false end
   for i,id in ipairs(c.skillList)do if r.skillList[i]~=id then return false end end
  end
 end
 return E().accept(msg,consumer)
end
function A.syncClient()
 if not Offline.state or not Offline.state.powerField then return end
 cardpowerfield:onLoginSkill(A.login(Offline));local c=A.counter(Offline);cardpowerfield:setUpdateCount(c.max-c.val)
end
function A.openClient()
 require('offline/ViewRefresh').run(Offline,{'powerField'},A.refresh)
 A.syncClient()
end
return A
