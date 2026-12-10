-- Original APK's seven-day login rewards, shared by the screen and local grant.
local R = {}
R.days = {
  {{'TB',288},{'BY',2000000},{'CARD',2,24500402},{'SCORE',500,61260000}},
  {{'TB',288},{'BY',2000000},{'CARD',2,24500402}},
  {{'TB',388},{'BY',3000000},{'CARD',2,24500402},{'CARD',1,21413400,75}},
  {{'TB',388},{'BY',3000000},{'SCORE',1000,61260000},{'SCORE',2000,68100001}},
  {{'TB',588},{'BY',4000000},{'SCORE',100,63000001}},
  {{'TB',588},{'BY',4000000},{'SCORE',200,68200001}},
  {{'TB',888},{'BY',5000000},{'CARD',1,24600404},{'CARD',2,21500400}}
}

function R.display(types)
  local result = {}
  for day,items in ipairs(R.days) do
    result[day] = {}
    for i,item in ipairs(items) do
      local count = tostring(item[2])
      if item[1]=='CARD' or item[1]=='SCORE' then count='x'..count end
      if item[4] then count='等级'..item[4]..count end
      result[day][i]={ResType=assert(types[item[1]]),ResID=item[3] or 0,ResCount=count}
    end
  end
  return result
end

local function calendarDay(t) return math.floor((t+8*3600)/86400) end

function R.refresh(O)
  local s=O.state
  local now=O.testRewardTime or os.time()
  local changed=false
  if not s.scores then s.scores={};changed=true end
  if not s.loginRewards then
    -- Existing saves start their reward week on their first upgraded login.
    s.loginRewards={started=now,unlocked=1,mask=0};changed=true
  end
  local r=s.loginRewards
  local unlocked=math.min(7,math.max(r.unlocked,calendarDay(now)-calendarDay(r.started)+1))
  if r.unlocked~=unlocked then r.unlocked=unlocked;changed=true end
  return changed
end

function R.received(mask,day) return math.floor(mask/2^(day-1))%2==1 end

function R.task(O)
  local r=O.state.loginRewards
  local nextDay=r.unlocked
  -- Missed rewards stay available offline; claim unlocked days in order.
  for day=1,r.unlocked do
    if not R.received(r.mask,day) then nextDay=day;break end
  end
  local task=require('offline/Tasks').task(O.state,require('offline/Tasks').now(O))
  task.regDay=nextDay;task.sumDay=0;task.loginAward=r.mask
  return task
end

function R.scores(O)
  local entries={}
  for id,value in pairs(O.state.scores) do
    entries[#entries+1]={scoreID=tonumber(id),scoreValue=value}
  end
  table.sort(entries,function(a,b)return a.scoreID<b.scoreID end)
  return {cardScoreItem=entries}
end

function R.claim(O,day)
  R.refresh(O)
  local s=O.state;local r=s.loginRewards;local p=card_cs_pb
  assert(day==math.floor(day) and day>=1 and day<=7,'登录奖励天数无效')
  assert(not R.received(r.mask,day),'这一天的奖励已经领取')
  assert(day<=r.unlocked,'这一天的登录奖励尚未开放，请明天再来')
  assert(day==R.task(O).regDay,'请先领取前一天的奖励')
  require('restable/card_scoredesc')
  local cards,scoreChanges={},{}
  local tb,by,nextID=s.role.tb,s.role.by,require('offline/CardInstances').highWater(s)
  -- Validate and construct the whole grant before changing any balance.
  for _,item in ipairs(R.days[day]) do
    local kind,count,id,level=unpack(item)
    if kind=='TB' then tb=tb+count
    elseif kind=='BY' then by=by+count
    elseif kind=='CARD' then
      for i=1,count do nextID=nextID+1;cards[#cards+1]=O.card(id,level or 1,nextID) end
    elseif kind=='SCORE' then
      assert(card_scoredesc[id],'缺少奖励道具配置')
      scoreChanges[#scoreChanges+1]={scoreID=id,scoreValue=(s.scores[tostring(id)] or 0)+count}
    else error('未知奖励类型') end
  end
  s.role.tb=tb;s.role.by=by;s.role.maxCardInstID=nextID
  for _,c in ipairs(cards) do s.cards[#s.cards+1]=c end
  for _,v in ipairs(scoreChanges) do s.scores[tostring(v.scoreID)]=v.scoreValue end
  r.mask=r.mask+2^(day-1)
  -- Money, inventory and claim bit are committed together before notification.
  O.save()
  for _,c in ipairs(cards) do O.emit(O.response(p.INSERT,'cardInsert',{card=c})) end
  for _,v in ipairs(scoreChanges) do O.emit(O.response(p.SCORE_CHG,'cardChg',v)) end
  O.property()
  O.emit(O.response(p.MISC,'cardMisc',{cmd=p.LOGIN_AWARD,loginAward=r.mask,task=R.task(O)}))
  O.log('login reward day '..day..' committed; mask='..r.mask..'; tb='..tb..'; by='..by..'; cards='..#s.cards)
end

return R
