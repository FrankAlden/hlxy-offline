-- Actual roster bonds. Collection ownership never enters this module.
local G={version=1};local DATA=require('offline/TeamGroupData')
local P=require('offline/TrumpProfiles')
local function clone(t)return require('offline/Tasks').clone(t)end
local function add(t,k,n)t[k]=(t[k]or 0)+n end
local function empty()return {hp=0,atk=0,stats={},groups={}}end
local function orderedKeys(t)local a={};for k in pairs(t)do a[#a+1]=k end;table.sort(a);return a end
local function qualified(u,need)
 return not u.buddy and DATA.accepts[u.resid]and DATA.accepts[u.resid][need]==true
end
local function match(d,units)
 local members,ok={},true
 for _,need in ipairs(d.needs)do
  local found={};for _,u in ipairs(units)do if qualified(u,need)then found[#found+1]=u end end
  table.sort(found,function(a,b)return a.instID<b.instID end)
  members[#members+1]={required=need,present=#found>0,resID=found[1]and found[1].resid or need}
  if #found==0 then ok=false end
 end
 return ok,members
end
function G.selection(units)
 local relevant,seen,positions={},{},{}
 for _,u in ipairs(units)do
  assert(type(u.instID)=='number'and u.instID>0 and u.instID%1==0 and not seen[u.instID],'羁绊参战实例缺失或重复')
  assert(card_hero_desc[u.resid]and(u.camp==nil or u.camp==0),'羁绊参战卡牌或阵营无效')
  seen[u.instID]=true
  if u.pos then assert(u.pos%1==0 and u.pos>=1 and u.pos<=6 and not positions[u.pos],'羁绊参战位置无效');positions[u.pos]=true end
  if not u.buddy then for _,id in ipairs(DATA.related[u.resid]or{})do relevant[id]=true end end
 end
 local selected={}
 for _,fid in ipairs(orderedKeys(relevant))do
  for _,id in ipairs(DATA.families[fid])do
   local yes,members=match(DATA.rows[id],units)
   if yes then selected[fid]={id=id,members=members};break end
  end
 end
 return selected,relevant
end
local function amount(b,u,pct,id,trump)
 assert(u.base and type(u.base.hp)=='number'and type(u.base.atk)=='number','羁绊缺少基础属性快照')
 b.hp=b.hp+math.floor(u.base.hp*(pct.hp or 0)/100)
 b.atk=b.atk+math.floor(u.base.atk*(pct.atk or 0)/100)
 for f,n in pairs(pct)do if f~='hp'and f~='atk'then add(b.stats,f,n)end end
 b.groups[#b.groups+1]={id=id,trump=trump or 0,percent=clone(pct)}
end
local function beneficiaries(d,units)
 local out={};for _,u in ipairs(units)do
  for _,need in ipairs(d.needs)do if qualified(u,need)then out[#out+1]=u;break end end
 end;return out
end
function G.calculate(units)
 local selected=G.selection(units);local out,effects,seen={},{},{}
 for _,u in ipairs(units)do
  out[u.instID]=empty()
  if not u.buddy and u.trumpEffects then
   for _,e in ipairs(P.forUnit(u,'combo'))do
    local key=e.source.trumpID..':'..e.source.effectIndex
    if not seen[key]then effects[#effects+1]=e;seen[key]=true end
   end
  end
 end
 table.sort(effects,function(a,b)
  return a.source.trumpID==b.source.trumpID and a.source.effectIndex<b.source.effectIndex or a.source.trumpID<b.source.trumpID
 end)
 for _,fid in ipairs(orderedKeys(selected))do
  local d=DATA.rows[selected[fid].id];local recipients=beneficiaries(d,units)
  for _,u in ipairs(recipients)do amount(out[u.instID],u,d.attrs,d.id)end
  for _,e in ipairs(effects)do
   local effectFamily=assert(DATA.comboFamily[e.params.comboName],'法宝组合缺少已核对ID映射')
   if effectFamily==fid then
    local pct={}
    if e.params.percent then for f,n in pairs(d.attrs)do pct[f]=n*e.params.percent/100 end end
    for attr,tier in pairs(e.params.vagueValues or{})do
     local f=assert(({hp='hp',attack='atk',critical='critPct'})[attr]);local index
     for i,n in ipairs(DATA.rules.tiers)do if n==tier then index=i end end
     assert(index,'法宝定性组合档缺少配置')
     add(pct,f,(f=='hp'or f=='atk')and DATA.rules.hpAttackPercent[index]or DATA.rules.statPoints[index])
    end
    for _,u in ipairs(recipients)do amount(out[u.instID],u,pct,d.id,e.source.trumpID)end
   end
  end
 end
 return out,selected
end
local caches=setmetatable({},{__mode='k'})
function G.roster(s,team)
 if not team then return s and s.team or {}end
 if not team.teammemberList then return team end
 local rows={};for pos,id in ipairs(team.teammemberList)do
  if id and id>0 and id~=INVALID_CARD_INST_ID and (not card_cs_pb or id~=card_cs_pb.FIGHT_BUDDY)then rows[#rows+1]={instID=id,arrayPos=pos}end
 end;return rows
end
function G.preview(s,roster)
 if not s then return {},{},{}end
 local wanted={};roster=G.roster(s,roster)
 for _,m in ipairs(roster)do wanted[m.instID]=true end
 local cards={};for id in pairs(wanted)do cards[id]=require('offline/CardIndex').find(s,id)end
 local units,key={},{DATA.revision,require('offline/TrumpEffectsRules').revision}
 for _,m in ipairs(roster)do local c=cards[m.instID]
  if c then units[#units+1]={instID=c.instID,resid=c.resID,pos=m.arrayPos,base=c};key[#key+1]=table.concat({c.instID,c.resID,c.hp,c.atk,m.arrayPos or 0},':')end
 end
 for _,v in ipairs(s.Trump and s.Trump.list or{})do key[#key+1]=v.id..':'..v.level end
 key=table.concat(key,'|');local old=caches[s]
 if old and old.key==key then return old.value,old.selected,units end
 for _,u in ipairs(units)do u.trumpEffects=P.snapshot(s,u.base)end
 local value,selected=G.calculate(units);caches[s]={key=key,value=value,selected=selected}
 return value,selected,units
end
function G.invalidate(s)if s then caches[s]=nil else caches=setmetatable({},{__mode='k'})end end
local observers={}
function G.observe(owner,fn)observers[owner]=fn end
function G.unobserve(owner)observers[owner]=nil end
function G.notify()for _,fn in pairs(observers)do fn()end end
local labels=setmetatable({},{__mode='k'})
function G.labelChanged(node,value)
 if labels[node]==value then return false end;labels[node]=value;return true
end
local current
function G.withTeam(team,fn)
 local old=current;current=team;local ok,v=pcall(fn);current=old;if not ok then error(v,0)end;return v
end
function G.additional(s,id,f)local b=G.preview(s,current)[id];return b and b[f]or 0 end
function G.view(s,resid,team)
 local _,selected,units=G.preview(s,team);local rows={}
 for _,fid in ipairs(DATA.related[resid]or{})do
  local chosen=selected[fid];local id=chosen and chosen.id
  if not id then
   for _,gid in ipairs(DATA.families[fid])do
    for _,need in ipairs(DATA.rows[gid].needs)do
     if DATA.accepts[resid]and DATA.accepts[resid][need]then id=gid;break end
    end
    if id then break end
   end
  end
  if id then local _,members=match(DATA.rows[id],units);rows[#rows+1]={id=id,active=chosen~=nil,members=members}end
 end
 table.sort(rows,function(a,b)return a.id<b.id end);return rows
end
local function inputs(units)
 local out,positions={},{};for _,u in ipairs(units)do
  assert(u.base and u.maxhp>0 and u.hp>=0,'羁绊本场生命或基础快照无效')
  assert(u.instID and not out[u.instID]and u.camp==0 and card_hero_desc[u.resid],'羁绊身份重复或无效')
  assert(u.pos and u.pos%1==0 and u.pos>=1 and u.pos<=6 and not positions[u.pos],'羁绊本场站位无效');positions[u.pos]=true
  out[u.instID]={resID=u.resid,baseHP=u.base.hp,baseATK=u.base.atk,maxhp=u.maxhp,atk=u.atk,buddy=u.buddy==true}
 end;return out
end
function G.open(ctx)
 local s=ctx.saved
 if not s or not s.teamGroupVersion then return end -- Frozen v42/older challenge.
 assert(s.teamGroupVersion==G.version,'羁绊快照版本不支持')
 if not s.teamGroups then
  assert(ctx.options.first,'旧挑战缺少羁绊数据，不能补算续战')
  local bonuses,selected=G.calculate(ctx.allies)
  local p={version=G.version,revision=DATA.revision,inputs=inputs(ctx.allies),bonuses=bonuses,selected=selected}
  p.integrity=P.checksum(p)
  local seed=ctx.options.talentBattle and ctx.options.talentBattle.combat.seed or 1
  s.teamGroups={snapshot=p,random={seed=(seed+438017)%2147483646+1}}
 end
 local p=s.teamGroups.snapshot
 assert(p and p.version==G.version and p.integrity==P.checksum(p),'羁绊快照完整性校验失败')
 assert(P.equal(p.inputs,inputs(ctx.allies)),'羁绊参战身份或本场属性发生变化')
 if s.groupBonuses then assert(P.equal(s.groupBonuses,p.bonuses),'本场羁绊结果不一致')else s.groupBonuses=clone(p.bonuses)end
 ctx.teamGroups=true;ctx.groupRand=require('offline/CardTalents').stream(s.teamGroups.random)
 if ctx.options.pvp and ctx.options.enemyPowerField and not s.enemyGroupBonuses then
  local views={};for _,u in ipairs(ctx.enemies)do
   local v={};for k,x in pairs(u)do v[k]=x end;v.camp=0;views[#views+1]=v
  end
  s.enemyGroupBonuses=G.calculate(views)
 end
 ctx.innateAmounts=ctx.innateAmounts or {}
 for _,a in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(a)do
  u.teamGroupBonus=u.camp==0 and assert(p.bonuses[u.instID])or(s.enemyGroupBonuses and s.enemyGroupBonuses[u.instID]or empty())
  local v=ctx.innateAmounts[u]
  if not v then v=require('offline/PowerFieldCombat').stats(ctx,u);require('offline/CardTalents').add(v,u);ctx.innateAmounts[u]=v end
  for k,n in pairs(u.teamGroupBonus.stats)do add(v,k,n)end
 end end
end
function G.applyInactive(ctx,u)
 if not ctx.teamGroups or(u.camp~=0 and not(ctx.options.pvp and ctx.saved.enemyGroupBonuses))then return end
 local b=assert(u.teamGroupBonus);u.maxhp=u.maxhp+b.hp;u.atk=u.atk+b.atk
 if ctx.options.first and u.hp>0 then u.hp=u.hp+b.hp end
 -- Aura HP has not been restored yet; TrumpEffects.finishHealth validates the full maximum.
end
function G.random(ctx,fallback,source,target,mode)
 if not ctx.groupRand then return fallback end
 local a=source.teamGroupBonus and source.teamGroupBonus.stats or{}
 local t=target.teamGroupBonus and target.teamGroupBonus.stats or{}
 local relevant=(a.critPct or 0)~=0
 if mode~='heal'and mode~='reborn'then relevant=relevant or(a.hitPct or 0)~=0 or(t.dodgePct or 0)~=0 or(t.tenacityPct or 0)~=0 end
 return relevant and ctx.groupRand or fallback
end
return G
