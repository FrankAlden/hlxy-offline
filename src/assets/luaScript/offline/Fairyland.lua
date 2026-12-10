-- v32: original Fairyland missions, restricted rosters and opening calendar.
-- Only the fixed stone quantities are user-confirmed offline supplements.
local F={version=1,rules={scoreID=61260000,stones={2,4,6,8,10},sweepEnabled=false}}
local catalog,seenScores
-- Static APK configuration only: one compiled schedule per configured realm.
-- No account, timestamp or operation history is retained in this cache.
local schedules={}
local function tables()
  require('restable/card_pworld_desc');require('restable/card_pworld_info_desc')
  require('restable/card_pworld_open_time');require('restable/card_time_pattern')
end
function F.isMission(id)
  require('restable/card_pworld_desc')
  local d=card_pworld_desc[id]
  return d~=nil and d.FeatureID>=4 and d.FeatureID<=9
end
function F.catalog()
  if catalog then return catalog end
  tables();local out={missions={}}
  local difficulties={'普通','困难','噩梦','炼狱','深渊'}
  for id,d in pairs(card_pworld_desc)do if F.isMission(id)then
    local rank
    for n,name in ipairs(difficulties)do if d.MissionName:sub(-#name)==name then rank=n end end
    assert(rank,'造化难度名称缺少原配置对应')
    local first
    for stage,w in ipairs(d.Rounds)do for _,monster in ipairs(w.Monsters)do
      if monster~=0 and not first then first=stage end
    end end
    assert(first,'造化缺少原敌人波次')
    local shown=false
    for _,score in ipairs(assert(card_pworld_info_desc[id]).AwardId)do if score==F.rules.scoreID then shown=true end end
    assert(shown,'造化飞升石来源缺少原预览依据')
    local realm=math.floor(id/100) -- Original TrumpPworldLogic team/open-time key.
    local opening
    for mid,t in pairs(card_pworld_open_time)do if math.floor(mid/100)==realm then
      assert(not opening,'造化开放时间配置重复');opening=t.TimePattern
    end end
    assert(opening,'造化缺少原开放时间')
    out.missions[id]={difficulty=rank,first=first,realm=realm,opening=opening}
  end end
  catalog=out;return out
end
function F.first(id)
  return F.isMission(id)and F.catalog().missions[id].first or require('offline/TowerMaterials').first(id)
end
-- Gregorian civil date -> Unix days, independent of host/device timezone.
local function stamp(s)
  local y,m,d,h,min,sec=s:match('^(%d+)/(%d+)/(%d+)/(%d+)/(%d+)/(%d+)$')
  assert(y,'造化起始日期无效');y,m,d,h,min,sec=tonumber(y),tonumber(m),tonumber(d),tonumber(h),tonumber(min),tonumber(sec)
  if m<=2 then y=y-1 end
  local era=math.floor(y/400);local yo=y-era*400
  local mp=m+(m>2 and -3 or 9)
  local doy=math.floor((153*mp+2)/5)+d-1
  local days=era*146097+yo*365+math.floor(yo/4)-math.floor(yo/100)+doy-719468
  return days*86400+h*3600+min*60+sec-8*3600
end
local function schedule(o)
  if schedules[o]then return schedules[o]end
  local p=assert(card_time_pattern[o.ID]);local spans={};local total=0
  for i=1,p.Num do local v=p.PatternUnit[i]
    local n,unit=v.PatternStr:match('^(%d+)([dhms])$')
    assert(n,'造化开放周期无法解析')
    n=tonumber(n)*({d=86400,h=3600,m=60,s=1})[unit]
    spans[#spans+1]={seconds=n,limit=v.Limit};total=total+n
  end
  assert(total>0,'造化开放周期为空')
  local value={spans=spans,total=total,start=stamp(o.StartTimeStr)}
  schedules[o]=value;return value
end
function F.window(id,now)
  local o=assert(F.catalog().missions[id]).opening
  local s=schedule(o);local spans,total,start=s.spans,s.total,s.start
  if now<start then return {open=false,start=start,finish=start}end
  local cycle=math.floor((now-start)/total)
  if (o.RepeatNum or 0)>0 and cycle>=o.RepeatNum then return {open=false,start=start+cycle*total,finish=start+cycle*total}end
  local at=start+cycle*total
  for _,v in ipairs(spans)do
    if now<at+v.seconds then return {open=v.limit>0,start=at,finish=at+v.seconds,limit=v.limit}end
    at=at+v.seconds
  end
  error('造化开放周期无效')
end
function F.refresh(O)
  local tx=O.taskTransaction;local l=O.state.fairyland
  -- Trust only within this transaction, after its complete validation. The
  -- transaction is discarded on success/failure; a restored/new state is rechecked.
  if tx and l~=nil and tx.fairylandState==l then return false end
  local now=O.testFairylandTime or require('offline/Tasks').now(O)
  assert(type(now)=='number'and now>=0 and now<math.huge,'造化时钟无效')
  local changed=false
  if l==nil then l={version=F.version,at=now,records={}};O.state.fairyland=l;changed=true end
  assert(type(l)=='table'and l.version==F.version and type(l.at)=='number'
    and l.at==l.at and math.abs(l.at)<math.huge and type(l.records)=='table','造化存档格式无法确认')
  for id,r in pairs(l.records)do
    assert(F.isMission(tonumber(id))and type(r)=='table'and type(r.period)=='number'
      and r.period==r.period and math.abs(r.period)<math.huge and type(r.wins)=='number'
      and r.wins>=0 and r.wins%1==0,'造化次数记录无效')
  end
  -- Preserve valid legacy overrides; the obsolete reset entry is not re-enabled.
  if l.activeStart~=nil then
    assert(type(l.activeStart)=='table','造化旧周期记录无效')
    for id,at in pairs(l.activeStart)do
      assert(F.isMission(tonumber(id))and type(at)=='number'and at==at
        and math.abs(at)<math.huge,'造化旧周期时间无效')
    end
  end
  if now>l.at then l.at=now end
  if tx then tx.fairylandState=l;if changed then tx.save=true end end
  return changed
end
local function prepared(O)
  local l=O.state.fairyland;local tx=O.taskTransaction
  if not(tx and l~=nil and tx.fairylandState==l)then F.refresh(O);l=O.state.fairyland end
  return l
end
function F.now(O)return prepared(O).at end
-- Player-activated window override: if the player started a new round for this
-- mission, use that forced window start instead of the real clock. Persisted so
-- query/exit/restart do not regenerate it; it never changes other missions/modes.
function F.effectiveNow(O,id)
  local l=prepared(O);local s=l.activeStart
  return s and s[tostring(id)] or l.at
end
local function remaining(l,id,w)
  if not w.open then return 0 end
  local r=l.records[tostring(id)]
  return math.max(0,card_pworld_desc[id].PlayLimit-(r and r.period==w.start and r.wins or 0))
end
function F.remaining(O,id)
  local w=F.window(id,F.effectiveNow(O,id))
  return remaining(O.state.fairyland,id,w)
end
function F.gate(O,id,count)
  local d=assert(card_pworld_desc[id]);assert(F.isMission(id),'非造化关卡')
  assert(O.state.role.level>=d.OpenLevel,'造化仙境在玩家60级开放')
  if d.PrevMissionID~=0 then assert(require('offline/MissionCatalog').stars(O.state,d.PrevMissionID)>0,'前置关卡尚未通关')end
  local w=F.window(id,F.effectiveNow(O,id));assert(w.open,'造化仙境当前时段未开放')
  assert(remaining(O.state.fairyland,id,w)>=(count or 1),'本开放时段该难度挑战次数已用完')
  return d,w
end
function F.roster(O,id,req)
  local rows=require('offline/BattleFormation').requestMembers(req)
  -- The standalone table is copied verbatim from original TrumpPworldConfig at build time.
  local prof=require('offline/FairylandProf')
  local count=0
  for _,m in ipairs(req.cardArray.members)do
    assert(m.instID~=card_cs_pb.FIGHT_BUDDY,'造化不能使用助战占位')
    local c=assert(O.find(m.instID),'造化参战卡不在背包中');local h=assert(card_hero_desc[c.resID])
    assert(h.Type==1 and prof[h.Prof]==card_pworld_desc[id].FeatureID,'造化只允许本境对应属性的主角卡')
    count=count+1
  end
  assert(count>0,'造化至少需要一张合法主角卡')
  assert(rows[req.cardArray.leaderInst],'造化队长必须属于本次参战阵容')
  return rows
end
function F.begin(O,run,req)
  local d,w=F.gate(O,run.id)
  assert(req.fightCount==F.first(run.id),'造化须从原有效波次开始')
  F.roster(O,run.id,req);assert(not run.apDebit and not run.fairyland,'造化挑战已经扣费')
  require('offline/Stamina').consume(O,d.ApCost)
  run.apDebit={version=1,amount=d.ApCost,at=F.now(O)}
  run.fairyland={version=1,period=w.start}
end
function F.recordClear(O,id)
  local _,w=F.gate(O,id)
  local l=O.state.fairyland;local key=tostring(id);local r=l.records[key]
  if not r or r.period~=w.start then r={period=w.start,wins=0};l.records[key]=r end
  r.wins=r.wins+1
end
function F.preview(id)
  local n=F.rules.stones[assert(F.catalog().missions[id]).difficulty]
  return {scoreID=F.rules.scoreID,num=n,guaranteed=true,text=require('offline/ActivityRewards').text(id)}
end
function F.material(O,id)
  local v=F.preview(id);require('offline/FeatureEconomy').score(O.state,v.scoreID,v.num)
  return {scoreID=v.scoreID,value=v.num},{scoreID=v.scoreID,scoreValue=O.state.scores[tostring(v.scoreID)]}
end
function F.missionInfo(O,id)
  local d=card_pworld_desc[id];local xp,by=0,0
  for stage,w in ipairs(d.Rounds)do for _,m in ipairs(w.Monsters)do if m~=0 then
    xp=xp+require('offline/CompletionRewards').experience(id,stage);by=by+500+stage*100;break
  end end end
  return {missionID=id,fightableNum=F.remaining(O,id),starNum=require('offline/MissionCatalog').stars(O.state,id),
    costAp=d.ApCost,costApMul=1000,lootBy=by,lootByMul=100,difficultyMul=100,awardXp=xp,awardXpMul=1000}
end
function F.acceptScore(O,msg)
  local v=msg.msg2c.cardChg
  if msg.eno~=0 or v.scoreID~=F.rules.scoreID then return true end
  if not O or not O.state then return false end
  if (O.state.scores[tostring(v.scoreID)]or 0)~=v.scoreValue then return false end
  seenScores=seenScores or setmetatable({},{__mode='k'})
  if seenScores[msg]then return false end;seenScores[msg]=true;return true
end
function F.acceptMissionInfo(O,info)
  if not F.isMission(info.missionID)then return true end
  if not O or not O.state then return false end
  local l=O.state.fairyland
  if not l then return false end -- Only a committed, initialized account accepts a reply.
  local now=l.activeStart and l.activeStart[tostring(info.missionID)]or
    math.max(l.at,O.testFairylandTime or require('offline/Tasks').now(O))
  local w=F.window(info.missionID,now)
  return info.fightableNum==remaining(l,info.missionID,w)
    and info.starNum==require('offline/MissionCatalog').stars(O.state,info.missionID)
end
return F
