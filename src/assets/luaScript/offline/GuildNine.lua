local B={};local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
function B.isMission(id)local d=card_pworld_desc and card_pworld_desc[id];return d and d.FeatureID==12 or false end
function B.ensure(O)
 local day=math.floor((T.now(O)+14400)/86400);local v=O.state.guildNine
 if v and not v.damageAccountingVersion then
  local run=O.state.fight;local r=run and run.guildNine and run.results[tostring(run.stage)]
  if r and r.guildBoss and v.lastHurt>0 and r.guildBoss.totalHurt==v.lastHurt then
   v.lastHurt=require('offline/NineRewards').damage(r);v.best=math.max(v.best,v.lastHurt)
  end
  v.damageAccountingVersion=2;O.save()
 end
 if v then require('offline/NineRewards').pay(O,v)end
 if not v or day>v.day then
  v={day=day,best=0,total=0,joins=0,lastHurt=0,lights={},damageAccountingVersion=2,previous=v and {best=v.best,joins=v.joins}or {best=0,joins=0}}
  O.state.guildNine=v;O.save()
 end
 return v
end
function B.base(O)
 local v=B.ensure(O)
 local function rank(gid,hurt,joins)return {GID=T.clone(gid),hurtVal=hurt,joinCount=joins,dailyPopularity=0}end
 return {lightList=v.lights,roleCur={rank(O.state.role.gid,v.best,v.joins)},roleLast={rank(O.state.role.gid,v.previous.best,v.previous.joins)},
  guildCur={rank({high=0,low=900000001},v.best,v.joins)},guildLast={rank({high=0,low=900000001},v.previous.best,v.previous.joins)}}
end
function B.execute(O,req)
 local p=card_cs_pb;local q=req.msg2s.guild;local v=B.ensure(O);local data={type=q.type}
 if q.type==p.GUILD_BOSS_BASEINFO then data.queryBossBase=B.base(O)
 elseif q.type==p.GUILD_BOSS_END then data.bossEnd={missionID=q.bossEnd.missionID,totalHurt=require('offline/LocalGuild').wireDamage(v.lastHurt)}
 elseif q.type==p.GUILD_BOSS_ROLEARRAY then
  local team=T.clone(v.lastTeam or {})
  if #team==0 then for _,m in ipairs(O.state.team)do for _,c in ipairs(O.state.cards)do if c.instID==m.instID then
   team[#team+1]={resID=c.resID,level=c.level,hp=c.hp,atk=c.atk,ultiSkillLv=c.ultiSkillLv or 1,leaderSkillID=c.leaderSkillID or 0}
  end end end end
  data.queryRoleArray={queryGid=T.clone(O.state.role.gid),team=team,bp=O.state.role.bp or 0}
 elseif q.type==p.GUILD_BOSS_LIGHT then
  return E.run(O,req,function()
   require('restable/card_guild_boss_light');local d=assert(card_guild_boss_light[q.bossLight.lightID])
   assert(d.ID==#v.lights+1,'请按顺序点亮灵珠')
   if q.bossLight.costType==p.L_COST_TB then E.money(O.state,'tb',-d.CostTb)
   elseif q.bossLight.costType==p.L_COST_LINGQI then E.point(O.state,p.POINTS_NIMBUS,-d.CostLinqi)
   else error('灵珠费用类型无效')end
   if math.random(1,10)<=d.SuccRate then
    v.lights[#v.lights+1]=T.clone(O.state.role.gid)
    local g=require('offline/LocalGuild').ensure(O)
    assert(E.uint(g.usable+d.Contribute)and E.uint(g.contribution+d.Contribute),'帮贡超出范围')
    g.usable=g.usable+d.Contribute;g.contribution=g.contribution+d.Contribute
    for id,num in pairs({[66000001]=d.GodWarrior,[66000002]=d.DragonScales,[66000003]=d.DragonBlood})do if num>0 then E.score(O.state,id,num)end end
   end
   return {type=p.GUILD,field='guild',payload={type=q.type,bossLight={lightList=v.lights}}}
  end)
 else error('九天星君请求无效')end
 O.emit(O.response(p.GUILD,'guild',data))
end
function B.prepare(O,q,b)
 local old=O.state.fight
 if old and old.guildNine and b and old.serial==b.serial and old.results[tostring(q.fightCount)]then return old,old.results[tostring(q.fightCount)]end
 assert(b and b.serial>(O.state.fightSerial or 0),'九天星君挑战编号已过期')
 B.ensure(O);local r={id=q.missionID,serial=b.serial,guildNine=true,freshFormation=true,stage=0,dropVersion=1,
  requests={[tostring(q.fightCount)]=b.fingerprint},leader=q.cardArray.leaderInst,hp={},cards={},kills={},results={},startLevel=O.state.role.level,startXp=O.state.role.xp}
 O.state.fight=r;O.state.fightSerial=r.serial;return r
end
function B.finish(O,run,result,enemies)
 local v=B.ensure(O);local hurt=require('offline/NineRewards').damage(result)
 v.lastHurt=hurt;v.total=v.total+hurt;v.best=math.max(v.best,hurt);v.joins=v.joins+1
 v.lastReward=require('offline/NineRewards').pay(O,v)
 result.awards.by=v.lastReward.by
 v.lastTeam={};for _,entry in ipairs(run.formation)do local c=entry.card;local x=entry.combat
  local card={resID=c.resID,level=c.level,hp=x.maxhp,atk=x.atk,ultiSkillLv=c.ultiSkillLv or 1,leaderSkillID=c.leaderSkillID or 0}
  if c.instID==run.leader then table.insert(v.lastTeam,1,card)else v.lastTeam[#v.lastTeam+1]=card end
 end
 local wire=require('offline/LocalGuild').wireDamage(hurt)
 result.guildBoss={missionID=run.id,curHurt=wire,totalHurt=wire,continueBy=0,continueTb=0,continueTimes=0}
 result.starNum=result.winnerCamp==0 and 3 or 0;run.finished=true;run.stage=result.fightCount;run.results[tostring(result.fightCount)]=T.clone(result)
end
return B
