-- Local restoration of the original 27-level / three-difficulty dream UI.
-- Original enemy formations and Shilian/Qichang rewards are read from the APK;
-- explicit fixed chest rules are shown in the in-game offline help.
local D={version=1,maxLevel=27,openLevel=90,cardMax=12,maxCards=60,boxMax=11}
-- Saved buffs/offers are validated during login, before mission catalog access.
require('restable/dream_buff_desc')
local E=require('offline/FeatureEconomy')
local T=require('offline/Tasks')
local catalog
local notices=setmetatable({},{__mode='k'})
local function copy(v)return T.clone(v)end
function D.catalog()
  if catalog then return catalog end
  require('restable/dream_desc');require('restable/dream_buff_desc')
  require('restable/card_pworld_desc');require('restable/card_monster_desc')
  local c={levels={},byID={}}
  for _,row in ipairs(dream_desc)do
    local diff=row.MissionID%1000
    assert(row.Level>=1 and row.Level<=27 and diff>=1 and diff<=3,'梦境关卡配置无效')
    assert(card_pworld_desc[row.MissionID],'梦境敌阵配置缺失')
    c.levels[row.Level]=c.levels[row.Level]or{}
    c.levels[row.Level][diff]=row;c.byID[row.MissionID]=row
  end
  for level=1,27 do for diff=1,3 do assert(c.levels[level][diff],'梦境难度配置缺失')end end
  catalog=c;return c
end
function D.isMission(id)return D.catalog().byID[id]~=nil end
local function month(now)return os.date('!%Y%m',now+28800)end
local function reset(l,day)
  l.day=day;l.level=1;l.cards={};l.buffs={};l.cardMax=D.cardMax
  l.pending=false;l.offers={};l.refreshNum=0;l.openBoxNum=0;l.enemies={};l.attempts={};l.dayPoint=0
  l.featureSerial=nil
end
function D.refresh(O)
  local now=T.now(O);local day=T.day(now);local l=O.state.dreamTrial;local changed=false
  if not l then
    l={version=D.version,revision=0,preDaylevel=1,month=month(now),monthPoint=0}
    reset(l,day);O.state.dreamTrial=l;changed=true
  end
  assert(l.version==D.version and E.uint(l.revision)and E.uint(l.day)
    and E.uint(l.level)and l.level>=1 and l.level<=28 and E.uint(l.preDaylevel)
    and l.preDaylevel>=1 and l.preDaylevel<=28 and type(l.cards)=='table'
    and type(l.buffs)=='table'and type(l.offers)=='table'and type(l.pending)=='boolean'
    and E.uint(l.cardMax)and l.cardMax>=D.cardMax and l.cardMax<=D.maxCards
    and E.uint(l.monthPoint)and E.uint(l.dayPoint)and type(l.enemies)=='table'and type(l.attempts)=='table'
    and E.uint(l.openBoxNum)and l.openBoxNum<=D.boxMax and E.uint(l.refreshNum)and l.refreshNum<=5,
    '梦境存档无法确认，未覆盖原记录')
  for id,value in pairs(l.buffs)do
    assert(dream_buff_desc[tonumber(id)]and E.uint(value),'梦境气场记录无效')
  end
  for i,v in ipairs(l.offers)do
    assert(i<=6 and dream_buff_desc[v.id]and E.uint(v.value)and v.value>0
      and(v.flag==0 or v.flag==1),'梦境气场报价无效')
  end
  for id,c in pairs(l.cards)do
    assert(tonumber(id)==c.instID and E.uint(c.curHp)and E.uint(c.maxHp)
      and c.maxHp>0 and c.curHp<=c.maxHp,'梦境剩余生命记录无效')
  end
  if day>l.day then
    l.preDaylevel=l.level;reset(l,day);l.revision=l.revision+1
    local q=E.points(O.state,card_cs_pb.POINTS_DREAM_QICHANG)
    if q>0 then E.point(O.state,card_cs_pb.POINTS_DREAM_QICHANG,-q)end
    changed=true
  end
  if day>=l.day and l.month~=month(now)then l.month=month(now);l.monthPoint=0;changed=true end
  return l,changed
end
-- Read-only quote; the existing skip transaction remains the only award writer.
function D.skipPreview(O)
  local l=O.state and O.state.dreamTrial
  if not l or l.pending then return nil end
  local last=D.skipLimit(l);if l.level>last then return nil end
  local v={day=l.day,revision=l.revision,first=l.level,last=last,by=0,dujie=0,shilian=0,qichang=0}
  for level=l.level,last do local row=D.catalog().levels[level][1]
    v.by=v.by+level*5000;v.dujie=v.dujie+10
    v.shilian=v.shilian+row.PointShilian;v.qichang=v.qichang+row.PointQichang
  end
  return v
end
function D.binding(O)
  local l=O.state and O.state.dreamTrial;return l and l.day or 0,l and l.revision or 0
end
local function mark(O,msg)
  local l=O.state.dreamTrial;notices[msg]={day=l.day,revision=l.revision};return msg
end
local function variant(level,diff)return(level+diff-2)%6 end
function D.mission(O,diff,level)
  local l=assert(O.state.dreamTrial);level=level or math.min(l.level,27)
  local row=assert(D.catalog().levels[level][diff]);local d=card_pworld_desc[row.MissionID]
  local index=variant(level,diff);local list={};local bp=0
  local remaining=level==l.level and l.enemies[tostring(diff)]or nil
  for pos=1,6 do
    local id=d.Rounds[index+1].Monsters[pos]or 0
    local m=id~=0 and assert(card_monster_desc[id])or nil
    local hp=m and m.Hp or 0
    list[pos]={monsterID=id,pos=pos,curHp=remaining and remaining[tostring(pos)]or hp,maxHp=hp}
    if m then bp=bp+math.floor(m.Hp/10+m.Atk*2)end
  end
  return{missionID=row.MissionID,index=index,bp=math.min(bp,4294967295),
    atkNum=l.attempts[tostring(diff)]or 0,list=list}
end
function D.info(O)
  local l=assert(O.state.dreamTrial);local cards,buffs={},{}
  for _,v in pairs(l.cards)do cards[#cards+1]=copy(v)end
  table.sort(cards,function(a,b)return a.instID<b.instID end)
  for id,value in pairs(l.buffs)do buffs[#buffs+1]={id=tonumber(id),value=value}end
  table.sort(buffs,function(a,b)return a.id<b.id end)
  return{preDaylevel=l.preDaylevel,level=l.level,cardInstMax=l.cardMax,
    missions={D.mission(O,1),D.mission(O,2),D.mission(O,3)},cardList=cards,buffList=buffs,
    openBoxNum=l.openBoxNum,buffRefresh={refreshNum=l.refreshNum,buffRefreshList=copy(l.offers)}}
end
local function offers(O,l)
  local ids={};for id in pairs(dream_buff_desc)do ids[#ids+1]=id end;table.sort(ids)
  l.offers={};l.refreshNum=l.refreshNum or 0
  for i=1,6 do
    local index=O.rand(#ids);local id=table.remove(ids,index);local d=dream_buff_desc[id]
    local value=({5,5,10,10,20,20})[i]
    if d.Type==card_cs_pb.DREAM_RECOVERY then value=value*5 end
    if d.Type==card_cs_pb.DREAM_CARD_LIMIT_ADD then value=i<=4 and 100 or 200 end
    l.offers[i]={id=id,value=value,flag=0}
  end
end
local function reward(O,row)
  local p=card_cs_pb;local l=O.state.dreamTrial
  E.point(O.state,p.POINTS_DREAM_SHILIAN,row.PointShilian)
  E.point(O.state,p.POINTS_DREAM_QICHANG,row.PointQichang)
  l.dayPoint=l.dayPoint+row.PointShilian;l.monthPoint=l.monthPoint+row.PointShilian
  assert(E.uint(l.dayPoint)and E.uint(l.monthPoint),'梦境积分超出协议范围')
end
local function pending(O,level,diff,freeBy,freePoint)
  local l=O.state.dreamTrial;l.pending=true;l.lastLevel=level;l.lastDiff=diff
  l.freeBy=freeBy or level*5000;l.freePoint=freePoint or diff*10
  l.openBoxNum=0;l.refreshNum=0;offers(O,l)
end
function D.skipLimit(l)
  local n=l.preDaylevel-(l.preDaylevel>=25 and 3 or 2)
  return math.max(0,math.min(26,n))
end
local function buyBuff(O,l,index)
  local p=card_cs_pb;local v=l.offers[index]
  assert(E.uint(index)and index>=1 and v and v.flag==0,'气场不存在或已购买')
  E.point(O.state,p.POINTS_DREAM_QICHANG,-({10,10,20,20,40,40})[index])
  local d=dream_buff_desc[v.id]
  if d.Type==p.DREAM_RECOVERY then
    for _,c in pairs(l.cards)do
      if c.curHp>0 then c.curHp=math.min(c.maxHp,c.curHp+math.floor(c.maxHp*v.value/100))end
    end
  elseif d.Type==p.DREAM_CARD_LIMIT_ADD then
    assert(l.cardMax<D.maxCards,'梦境上阵卡牌上限已满')
    l.cardMax=math.min(D.maxCards,l.cardMax+v.value/100)
    l.buffs[tostring(v.id)]=(l.buffs[tostring(v.id)]or 0)+v.value
  else l.buffs[tostring(v.id)]=(l.buffs[tostring(v.id)]or 0)+v.value end
  v.flag=1
end
function D.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.dream
  local l,changed=D.refresh(O)
  if q.cmd==p.DREAM_INFO then
    local msg=O.response(p.DREAM,'dream',{cmd=q.cmd,info=D.info(O)})
    if changed then O.save()end;O.emit(mark(O,msg));return
  end
  if q.cmd==p.DREAM_TOP then
    local top={list={},rank=0,monthTopList={},monthRank=0,monthPointShilian=l.monthPoint}
    if l.dayPoint>0 then top.rank=1;top.list={{gid=copy(O.state.role.gid),pointShilian=l.dayPoint,level=math.min(l.level,27)}}end
    if l.monthPoint>0 then top.monthRank=1;top.monthTopList={{gid=copy(O.state.role.gid),pointShilian=l.monthPoint}}end
    if changed then O.save()end;O.emit(mark(O,O.response(p.DREAM,'dream',{cmd=q.cmd,top=top})));return
  end
  assert(O.state.role.level>=D.openLevel,'梦境渡劫90级开放')
  E.attach(O,req);local bound=E.binding(req)
  assert(bound.dreamDay==l.day and(bound.dreamRevision==l.revision
    or(l.featureSerial==bound.serial and bound.dreamRevision+1==l.revision)),'梦境进度已改变，请重新进入')
  E.run(O,req,function()
    local payload={cmd=q.cmd}
    if q.cmd==p.DREAM_SKIP then
      assert(not l.pending and l.level<=D.skipLimit(l),'今日可跳过的梦境已用完')
      local freeBy,freePoint,last=0,0,l.level
      while l.level<=D.skipLimit(l)do
        local row=D.catalog().levels[l.level][1];reward(O,row)
        freeBy=freeBy+l.level*5000;freePoint=freePoint+10;last=l.level;l.level=l.level+1
      end
      l.enemies={};l.attempts={};pending(O,last,1,freeBy,freePoint)
      payload.info=D.info(O)
    else
      assert(l.pending,'当前没有待处理的梦境宝箱或气场')
      if q.cmd==p.DREAM_OPEN_BOX then
        assert(l.openBoxNum<D.boxMax,'本关宝箱开启次数已满')
        local count=l.openBoxNum
        local fee=count==0 and 0 or(count==1 and 10 or(count<=4 and 20 or(count<=7 and 40 or 100)))
        E.money(O.state,'tb',-fee)
        local by=count==0 and l.freeBy or l.lastLevel*5000
        local point=count==0 and l.freePoint or l.lastDiff*10
        E.money(O.state,'by',by);E.point(O.state,p.POINTS_DREAM_DUJIE,point)
        l.openBoxNum=count+1
        payload.openBox={openBoxNum=l.openBoxNum,Xp=0,By=by,
          list={{type=p.AWARD_POINT,id=p.POINTS_DREAM_DUJIE,value=point}}}
      elseif q.cmd==p.DREAM_BUFF_REFRESH then
        assert(l.refreshNum<5,'本关气场刷新次数已满')
        E.money(O.state,'by',-p.DREAM_BUFF_REFRESH_COST_BY)
        l.refreshNum=l.refreshNum+1;offers(O,l)
        payload.buffRefresh={refreshNum=l.refreshNum,buffRefreshList=copy(l.offers)}
      elseif q.cmd==p.DREAM_BUFF_ADD then
        buyBuff(O,l,q.buffIndex+1);payload.info=D.info(O)
      elseif q.cmd==p.DREAM_BUFF_FINISH then
        assert(l.openBoxNum>0,'请先领取本关免费宝箱')
        -- The client only marks choices locally; commit all checked slots in
        -- one transaction so cancellation is free and a failed purchase rolls
        -- back points, healing, card limits and progress together.
        local mask=q.buffIndex
        assert(E.uint(mask)and mask<64,'气场选择无效')
        for index=1,6 do
          if math.floor(mask/2^(index-1))%2==1 then buyBuff(O,l,index)end
        end
        l.pending=false;l.offers={};payload.info=D.info(O)
      else error('梦境操作类型无效')end
    end
    l.revision=l.revision+1
    l.featureSerial=bound.serial
    return{type=p.DREAM,field='dream',payload=payload}
  end)
end
function D.prepare(O,req,bound)
  assert(bound,'梦境挑战缺少操作编号')
  local l=D.refresh(O);local old=O.state.fight
  if bound.serial<=(O.state.fightSerial or 0)then
    assert(old and old.dream and old.serial==bound.serial and old.id==req.missionID
      and old.requests[tostring(req.fightCount)]==bound.fingerprint,'梦境挑战已过期')
    assert(old.dream.day==l.day and old.dream.afterRevision==l.revision,'梦境结算已变化，不能重放旧挑战')
    return old,assert(old.results[tostring(req.fightCount)])
  end
  assert(O.state.role.level>=D.openLevel and not l.pending and l.level<=27,'请先完成当前宝箱/气场，或今日梦境已完成')
  assert(bound.dreamDay==l.day and bound.dreamRevision==l.revision,'梦境挑战进度已变化，请重新布阵')
  local row=assert(D.catalog().byID[req.missionID]);local diff=req.missionID%1000
  assert(row.Level==l.level and req.fightCount==variant(l.level,diff)+1,'梦境关卡或敌阵已变化')
  local map=require('offline/BattleFormation').requestMembers(req);local used,new=0,0
  for _ in pairs(l.cards)do used=used+1 end
  for id in pairs(map)do
    assert(id~=card_cs_pb.FIGHT_BUDDY and O.find(id),'梦境不允许助战或不存在的卡牌')
    local saved=l.cards[tostring(id)]
    assert(not saved or saved.curHp>0,'阵亡卡牌今日不能再次上阵')
    if not saved then new=new+1 end
  end
  assert(new+used<=l.cardMax,'梦境可上阵卡牌总数不足')
  local run={dream={day=l.day,level=l.level,diff=diff,revision=l.revision,buffs=copy(l.buffs)},
    serial=bound.serial,id=req.missionID,stage=0,freshFormation=true,hp={},cards={},kills={},results={},
    requests={[tostring(req.fightCount)]=bound.fingerprint},by=0,exp=0,tb=0,
    startLevel=O.state.role.level,startXp=O.state.role.xp}
  O.state.fightSerial=run.serial;O.state.fight=run;return run
end
function D.stats(run,u)
  if u.camp~=0 or not run.dream then return end
  local h=assert(card_hero_desc[u.resid]);local out={}
  local keys={[1]='physicalResistPct',[2]='magicResistPct',[3]='physicalAttackPct',[4]='magicAttackPct',[5]='criticalPct'}
  for id,value in pairs(run.dream.buffs)do local d=assert(dream_buff_desc[tonumber(id)])
    if d.Type==card_cs_pb.DREAM_STRENGTHEN and(d.Prof==0 or d.Prof==h.Prof)then
      local key=assert(keys[d.Attr]);out[key]=(out[key]or 0)+value
    end
  end
  u.dreamStats=out
end
function D.health(O,run,allies,enemies)
  local l=O.state.dreamTrial
  for _,u in ipairs(allies)do local v=l.cards[tostring(u.instID)]
    if v then u.hp=math.min(v.curHp,u.maxhp)end
  end
  local saved=l.enemies[tostring(run.dream.diff)]
  if saved then for _,u in ipairs(enemies)do u.hp=saved[tostring(u.pos)]or u.maxhp end end
end
function D.finish(O,run,result,allies,enemies,hp)
  local l=O.state.dreamTrial;local diff=run.dream.diff;local row=D.catalog().byID[run.id]
  assert(l.day==run.dream.day and l.revision==run.dream.revision,'梦境战斗期间进度变化')
  local previous=D.mission(O,diff);l.attempts[tostring(diff)]=(l.attempts[tostring(diff)]or 0)+1
  for _,u in ipairs(allies)do l.cards[tostring(u.instID)]={instID=u.instID,curHp=u.hp,maxHp=u.maxhp}end
  local remaining={};for _,u in ipairs(enemies)do remaining[tostring(u.pos)]=u.hp end
  l.enemies[tostring(diff)]=remaining
  previous.atkNum=l.attempts[tostring(diff)]
  for _,m in ipairs(previous.list)do m.curHp=remaining[tostring(m.pos)]or m.curHp end
  local won=result.winnerCamp==0
  if won then
    reward(O,row);l.level=l.level+1;l.enemies={};l.attempts={};pending(O,row.Level,diff)
    result.starNum=#result.deadCards.insts==0 and 3 or 2
  end
  l.revision=l.revision+1;run.dream.afterRevision=l.revision
  run.dreamNotice={cmd=card_cs_pb.DREAM_ATK,atk={level=row.Level,mission=previous,
    pointQichang=won and row.PointQichang or 0,pointShilian=won and row.PointShilian or 0,info=D.info(O)}}
  run.hp=hp;run.finished=true;run.stage=result.fightCount;run.results[tostring(result.fightCount)]=result
end
function D.message(O,run)
  local msg=O.response(card_cs_pb.DREAM,'dream',run.dreamNotice)
  notices[msg]={day=run.dream.day,revision=run.dream.afterRevision};return msg
end
function D.accept(msg)
  if not E.accept(msg,'DreamLogic')then return false end
  local mark=notices[msg]
  if mark then local l=Offline.state.dreamTrial;return l and l.day==mark.day and l.revision==mark.revision end
  return true
end
function D.syncClient()
  local O=Offline;local req=card_cs_pb.CltPkgBody();req.msg2s.type=card_cs_pb.DREAM;req.msg2s.dream.cmd=card_cs_pb.DREAM_INFO
  if not O.send(req)or O.lastError or not O.state.dreamTrial then return false end
  local msg=O.response(card_cs_pb.DREAM,'dream',{cmd=card_cs_pb.DREAM_INFO,info=D.info(O)})
  DreamLogic:rspInfo(msg.msg2c.dream.info)
  DreamLogic.iShiLianPoint=E.points(O.state,card_cs_pb.POINTS_DREAM_SHILIAN)
  DreamLogic.iQiChangPoint=E.points(O.state,card_cs_pb.POINTS_DREAM_QICHANG)
  DreamLogic.iDuJiePoint=E.points(O.state,card_cs_pb.POINTS_DREAM_DUJIE)
  DreamLogic.bHasInitTeam=false;return true
end
function D.description()
  return '90级开放，共27重梦境，每重可选普通、困难、噩梦。每次挑战一组原包敌阵，不扣体力。胜利后按原表获得试炼、气场积分。\n'
    ..'每日可使用12张不同卡牌，剩余生命保留，阵亡卡次日恢复。气场可提升上限，最多60张；气场属性只在梦境生效。每日零点重置进度、生命和气场，试炼、渡劫积分保留。\n'
    ..'每重首箱免费：金币5000×重数，渡劫积分10×难度。额外宝箱按原界面收钻石，最多11箱。气场点击勾选，再点取消，确定后统一扣积分并生效；刷新清除未确认选择。气场刷新每次10万金币，每重最多5次。\n'
    ..'渡劫积分可在梦境商店消费；商店刷新50万金币，不限次数。排行榜仅列本地角色，不发跨服排名奖励。'
end
return D
