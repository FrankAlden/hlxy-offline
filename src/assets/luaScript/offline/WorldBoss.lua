-- v114: always open, unlimited continuations, explicit settled rounds.
-- Four bounded ledgers; reward formulas, combat and continuation prices unchanged.
local W={version=3,hp=1000000000,legacyHp=100000000,by=50000,tb=20}
local E=require('offline/FeatureEconomy')
local T=require('offline/Tasks')
local ids={41304101,41304201,41304301,41304401}
W.ids=ids
W.scope={scoreIDs={64570001,64571001,65013000,68200001,67120003,64470001,64471001},pointIDs={},newCards={}}
local compiled
local actions=setmetatable({},{__mode='k'})
local function uint(x)return E.uint(x)end
function W.isBoss(id)return id==ids[1]or id==ids[2]or id==ids[3]or id==ids[4]end
-- Internal intent, like the existing epoch/revision envelope; never invent a protobuf field.
function W.action(req)return actions[req]or'finish'end
function W.bindRestart(req)
 assert(not E.binding(req),'世界领主操作已绑定')
 assert(req.msg2s.type==card_cs_pb.BOSS and req.msg2s.boss.cmd==card_cs_pb.BOSS_FINISH,'世界领主操作类型无效')
 actions[req]='restart'
end
function W.catalog()
 if compiled then return compiled end
 require('restable/card_boss_desc');require('restable/card_pworld_desc');require('restable/card_monster_desc')
 require('restable/card_scoredesc')
 local out={}
 for _,id in ipairs(ids)do
  local d=assert(card_pworld_desc[id]);local b=assert(card_boss_desc[id])
  local count=0;for stage,wave in ipairs(d.Rounds)do for pos,mid in ipairs(wave.Monsters)do if mid~=0 then
   assert(stage==3 and pos==5 and card_monster_desc[mid],'世界领主原敌阵已变化');count=count+1
  end end end
  assert(count==1 and d.FeatureID==1 and d.ApCost==0 and d.OpenLevel==60 and b.CardID>0,'世界领主原规则已变化')
  out[id]={level=d.OpenLevel,
   resistance=(id==ids[1]or id==ids[3])and'magicResistPct'or'physicalResistPct'}
 end
 for _,id in ipairs(W.scope.scoreIDs)do assert(card_scoredesc[id],'世界领主奖励配置缺失 '..id)end
 compiled=out;return out
end
function W.window(id,now)
 assert(W.isBoss(id)and uint(now),'世界领主身份或时间无效')
 return{open=true,unlimited=true,start=0,finish=4294967295,nextStart=4294967295}
end
-- v117 HP-only on v114: old rounds retain their original one-hundred-million limit.
function W.maxHp(v)
 if v.maxHp==nil then assert(v.hpRule==nil,'世界领主生命版本缺失');return W.legacyHp end
 assert((v.hpRule==1 and v.maxHp==W.legacyHp)or(v.hpRule==2 and v.maxHp==W.hp),'世界领主生命规则无效')
 return v.maxHp
end
function W.validate(s)
 local a=s.worldBoss;if a==nil then return end
 assert(type(a)=='table'and(a.version==1 or a.version==2 or a.version==W.version)and type(a.bosses)=='table','世界领主存档版本无效')
 for k,v in pairs(a.bosses)do
  assert(W.isBoss(tonumber(k))and tostring(tonumber(k))==k and type(v)=='table','世界领主记录身份无效')
  for _,field in ipairs({'epoch','period','nextStart','observed','hp','damage','best','attempts','revision'})do assert(uint(v[field]),'世界领主字段无效 '..field)end
  -- v111: lastHurt is optional so saves written before v111 still load (uint(nil) is false).
  assert(v.lastHurt==nil or uint(v.lastHurt),'世界领主字段无效 lastHurt')
  -- v111: closed now means "this period is over" (killed / attempts used up / window shut).
  -- Settling a period early no longer closes it, so paid no longer implies closed. What must
  -- still hold is the converse: a finished period cannot be left unsettled.
  assert(v.epoch>0 and v.hp<=W.maxHp(v) and v.damage==W.maxHp(v)-v.hp and v.best>=v.damage and v.best<=W.hp
   and(a.version~=1 or v.attempts<=4)and type(v.closed)=='boolean'and type(v.paid)=='boolean'
   and(not v.closed or v.paid),'世界领主进度冲突')
 end
end
function W.record(s,id)return s.worldBoss and s.worldBoss.bosses[tostring(id)]end
function W.identity(s,id)
 local v=W.record(s,id);return v and v.epoch or 0,v and v.revision or 0
end
local amounts={{1,0,250000,1,5,1},{2,0,300000,1,6,2},{3,0,400000,2,8,3},{4,0,400000,2,10,4},{5,1,600000,3,12,6},{6,2,800000,3,15,8}}
function W.awards(id,damage,killed)
 local weak=id==ids[3]or id==ids[4]
 local thresholds=weak and{84000,250000,500000,1000000,1400000,1700000}or{250000,700000,1400000,2700000,5400000,11000000}
 local tier=0;for i,n in ipairs(thresholds)do if damage>=n then tier=i end end
 local a={by=0,tb=0,exp=0,jifen={jifenIDs={}}}
 local function score(id,n)if n>0 then a.jifen.jifenIDs[#a.jifen.jifenIDs+1]={scoreID=id,value=n}end end
 if tier>0 then local v=amounts[tier];a.by=v[3];score(64570001,v[1]);score(64571001,weak and math.max(0,tier-2)or v[2])
  score(65013000,v[4]);score(68200001,v[5]);score(67120003,v[6])end
 if killed then score(64470001,10);score(64471001,10)end
 return a,tier
end
function W.pay(O,id,v)
 if v.paid then return nil end
 local a=W.awards(id,v.damage,v.hp==0)
 E.money(O.state,'by',a.by);for _,s in ipairs(a.jifen.jifenIDs)do E.score(O.state,s.scoreID,s.value)end
 v.paid=true;v.closed=true
 v.revision=v.revision+1;v.awards=a
 return a
end
local function newRecord(now,best,epoch)
 assert(uint(epoch)and epoch>0,'世界领主轮次编号超限')
 return{epoch=epoch,period=now,nextStart=4294967295,observed=now,
  maxHp=W.hp,hpRule=2,hp=W.hp,damage=0,best=best,attempts=0,revision=0,closed=false,paid=false,lastHurt=0}
end
function W.refresh(O,id)
 assert(W.isBoss(id),'世界领主不存在');local now=T.now(O);local w=W.window(id,now)
 W.catalog() -- Cached static validation; no inventory/history walk.
 W.validate(O.state)
 local v=W.record(O.state,id);local changed=false
 local a=O.state.worldBoss
 if a and a.version~=W.version then
  -- One bounded migration (at most four records). Preserve HP, damage, paid awards,
  -- best, counters and timestamps. Paid v111 records cannot be reopened for a second award.
  for _,r in pairs(a.bosses)do
   if a.version==1 and r.paid then r.closed=true end
   if r.maxHp==nil then r.maxHp=W.legacyHp;r.hpRule=1 end
  end
  a.version=W.version;changed=true
 end
 if not v then
  O.state.worldBoss=O.state.worldBoss or{version=W.version,bosses={}}
  v=newRecord(now,0,1);O.state.worldBoss.bosses[tostring(id)]=v;changed=true
 end
 -- v111: saves written before v111 have no lastHurt; backfill once (0 = no fight yet).
 if v.lastHurt==nil then v.lastHurt=0;changed=true end
 return v,w,changed
end
-- Shared continuation availability for BOSS_INFO and FIGHT_RESULT. Before the first
-- fight there is no paid continuation; a settled round requires explicit restart.
local function continueLeft(v)
 -- Existing unsigned wire field is a capability bit in unlimited mode, not a quota.
 -- The world-boss UI renders 不限次数; guild boss continues to use its original count.
 return(not v.closed and not v.paid and v.hp>0 and v.attempts>0)and 1 or 0
end
function W.info(O,id)
 local v=W.record(O.state,id)
 return{bossID=id,remainTimes=(not v.closed and not v.paid and v.hp>0)and 1 or 0,continueTimes=continueLeft(v),
  continueBy=W.by,continueTb=W.tb,hpPercent=math.floor(v.hp*10000/W.maxHp(v)),bossRefreshTime=v.hp==0 and 31 or 0,
  isDead=v.hp==0 and 1 or 0,refreshTimeout=0,isAtked=v.attempts>0 and 1 or 0,myTop=0,myHurt=v.damage,hurtTop={},hpMod=0,historyBest=v.best}
end
-- v111: 本场伤害（上一场对领主的有效扣血）。协议里没有这个字段（CSBossInfo / bossFightS
-- 都没有 lastHurt），而约束是"不新增协议字段"，所以它通过这个后端访问器暴露给离线客户端，
-- 不进 BOSS_INFO 回包（BATTLE 回包里的 curHurt 仍然是本场值）。
function W.lastHurt(s,id)local v=W.record(s,id);return v and(v.lastHurt or 0)or 0 end
function W.acceptInfo(O,info)
 if not info or not W.isBoss(info.bossID)or not W.record(O.state,info.bossID)then return false end
 local current=W.info(O,info.bossID)
 for _,k in ipairs({'remainTimes','continueTimes','hpPercent','isAtked','myHurt','historyBest','isDead'})do
  if current[k]~=info[k]then return false end
 end
 return true
end
local function before(O)
 local s={scope=W.scope,scores={},cards={},missionAwards={points={}},by=O.state.role.by,tb=O.state.role.tb,accuTb=O.state.role.accuTb}
 for _,id in ipairs(W.scope.scoreIDs)do s.scores[tostring(id)]=O.state.scores[tostring(id)]or 0 end
 return s
end
function W.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.boss;assert(W.isBoss(q.bossID),'世界领主不存在')
 assert(O.state.role.level>=60,'世界领主在60级开放')
 if q.cmd==p.BOSS_INFO then
  local b=before(O);local v,w,changed=W.refresh(O,q.bossID)
  local msg=O.response(p.BOSS,'boss',{cmd=p.BOSS_INFO,bossInfo=W.info(O,q.bossID)})
  local notices=E.resources(O,b);if changed then O.save()end
  for _,m in ipairs(notices)do O.emit(m)end;O.emit(msg);return
 end
 assert(q.cmd==p.BOSS_FINISH,'本地世界领主不提供排名')
 E.run(O,req,function(bound)
  local v=W.record(O.state,q.bossID)
  assert(v and v.epoch==bound.bossEpoch and v.revision==bound.bossRevision,'世界领主活动已变化，请重新进入')
  v=W.refresh(O,q.bossID)
  if bound.bossAction=='restart' then
   assert(v.closed and v.paid,'请先结束本轮并结算奖励')
   local fight=O.state.fight
   assert(not(fight and fight.worldBoss and fight.id==q.bossID and not fight.finished),'世界领主战斗尚未完成')
   v=newRecord(T.now(O),v.best,v.epoch+1);O.state.worldBoss.bosses[tostring(q.bossID)]=v
  else
   assert(bound.bossAction=='finish' and v.attempts>0,'尚未挑战世界领主')
   W.pay(O,q.bossID,v)
  end
  v.observed=T.now(O)
  return{type=p.BOSS,field='boss',payload={cmd=p.BOSS_FINISH,bossInfo=W.info(O,q.bossID)}}
 end,W.scope)
end
function W.prepare(O,req,b)
 assert(b,'世界领主挑战缺少操作编号')
 local old=O.state.fight;local highest=math.max(O.state.fightSerial or 0,old and old.serial or 0)
 if b.serial<=highest then
  assert(old and old.worldBoss and old.serial==b.serial and old.id==req.missionID,'世界领主挑战已过期')
  assert(old.requests['3']==b.fingerprint,'世界领主重复请求不一致')
  local v=W.record(O.state,old.id);assert(v and v.epoch==old.worldBoss.epoch,'世界领主结果已过期')
  local result=assert(old.results['3'],'世界领主结果尚未提交')
  assert(v.attempts==old.worldBoss.attempt and(not v.paid or result.bossInfo.continueTimes==0),'本轮已结算，旧续战结果已过期')
  return old,result
 end
 local v,w,changed=W.refresh(O,req.missionID)
 assert(O.state.role.level>=60,'世界领主在60级开放')
 -- Even a rollover query cannot turn an old button envelope into a new attempt.
 assert((b.bossEpoch==v.epoch or(b.bossEpoch==0 and v.attempts==0 and v.epoch==1))and b.bossRevision==v.revision,'世界领主资格已变化，请刷新后重试')
 assert(req.fightCount==3 and v.hp>0 and not v.closed and not v.paid,'本轮已结算，请主动开启新一轮')
 assert(uint(v.attempts+1),'世界领主累计挑战编号超限')
 local cost=req.bossInfo.continueType
 if v.attempts==0 then assert(cost==0,'首次挑战免费，请重新进入')
 else assert(cost==card_cs_pb.BOSS_C_BY or cost==card_cs_pb.BOSS_C_TB,'请选择金币或钻石续战')end
 local run={worldBoss={version=2,maxHp=W.maxHp(v),hpRule=v.hpRule or 1,epoch=v.epoch,attempt=v.attempts+1,startHp=v.hp,cost=cost},serial=b.serial,id=req.missionID,
  stage=0,hp={},cards={},kills={},results={},requests={['3']=b.fingerprint},by=0,exp=0,tb=0,startLevel=O.state.role.level,startXp=O.state.role.xp}
 O.state.fightSerial=b.serial;O.state.fight=run
 return run
end
function W.begin(O,run,req)
 local v=assert(W.record(O.state,run.id));local b=run.worldBoss
 assert(b.epoch==v.epoch and b.attempt==v.attempts+1 and b.startHp==v.hp,'世界领主挑战身份变化')
 if b.cost==card_cs_pb.BOSS_C_BY then E.money(O.state,'by',-W.by)
 elseif b.cost==card_cs_pb.BOSS_C_TB then E.money(O.state,'tb',-W.tb)end
 v.attempts=b.attempt;v.revision=v.revision+1;v.observed=T.now(O)
 run.apDebit={version=1,amount=0,at=v.observed}
end
function W.enemy(run,u)
 if not run.worldBoss then return end
 assert(u.pos==5,'世界领主敌阵位置无效')
 u.maxhp=W.maxHp(run.worldBoss);u.hp=run.worldBoss.startHp;u.boss=true
 u.worldBossStats={[W.catalog()[run.id].resistance]=50}
end
function W.finish(O,run,result,enemies,hp)
 local v=assert(W.record(O.state,run.id));assert(v.epoch==run.worldBoss.epoch and v.attempts==run.worldBoss.attempt,'世界领主结算身份变化')
 local enemy=assert(enemies[1]);assert(#enemies==1 and uint(enemy.hp)and enemy.hp<=v.hp,'世界领主生命结果无效')
 local damage=v.hp-enemy.hp;v.hp=enemy.hp;v.damage=W.maxHp(v)-v.hp;v.lastHurt=damage
 local best=v.damage>v.best;v.best=math.max(v.best,v.damage);v.revision=v.revision+1
 if v.hp==0 then result.awards=W.pay(O,run.id,v)or v.awards end
 result.bossInfo={curHurt=damage,totalHurt=v.damage,continueBy=W.by,continueTb=W.tb,continueTimes=continueLeft(v),
  exceedPercent=0,newHistoryBest=best and 1 or 0}
 run.hp=hp;run.finished=true;run.stage=3;run.results['3']=result
 local notices={};for _,a in ipairs(result.awards.jifen and result.awards.jifen.jifenIDs or{})do notices[#notices+1]={scoreID=a.scoreID,scoreValue=O.state.scores[tostring(a.scoreID)]}end
 return notices,{kind='worldBoss',count=run.worldBoss.attempt==1 and 1 or 0}
end
return W

