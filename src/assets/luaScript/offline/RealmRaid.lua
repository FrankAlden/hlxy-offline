local R={}
local Tasks=require('offline/Tasks')
local Work=require('offline/TrustWork')
local Arena=require('offline/LocalArena')
local Combat=require('offline/RealmRaidCombat')

R.stageRewards={{30,5,3},{40,8,4},{50,10,5},{70,14,7},{90,18,9},{110,22,11},{140,28,14},{180,36,18},{240,48,24},{320,64,32}}
R.bonus={0,20,40}

local function today(O) return Tasks.day(Tasks.now(O)) end
local function empty()
 return {stage=0,rounds=0,finishedAt=0,lossMail=false,assistMails=0}
end

local function initial(day)
 return {version=1,day=day,serial=0,mailSerial=0,mail={},dayResult=empty(),highest=0}
end

local function checked(O)
 local ledger=O.state.realmRaid
 if ledger then
  assert(ledger.version==1 and type(ledger.mail)=='table' and type(ledger.dayResult)=='table',
   '三界讨伐记录版本无效')
 end
 return ledger
end

local function copy(t)
 local v={}
 for k,x in pairs(t)do v[k]=x end
 return v
end

local function mail(O,ledger,title,rewards)
 local p=card_cs_pb
 ledger.mailSerial=ledger.mailSerial+1
 assert(ledger.mailSerial<100000000,'三界讨伐邮件编号超限')
 local list={}
 local gold,fragments,trump=rewards[1],rewards[2],rewards[3]
 if gold>0 then list[#list+1]={type=p.MAIL_ACC_BY,accID=0,Num=gold*10000}end
 if fragments>0 then list[#list+1]={type=p.MAIL_ACC_SCORE,accID=p.FRACTION_REPLACER_ID,Num=fragments}end
 if trump>0 then list[#list+1]={type=p.MAIL_ACC_SCORE,accID=65000002,Num=trump}end
 ledger.mail[#ledger.mail+1]={idx=710000000+ledger.mailSerial,title=title,srcType=p.MAIL_SRC_SYS,
  sendTime=Tasks.now(O),readTime=0,fetchTime=0,acclist=list}
end

local function write(O,ledger)
 local before=O.state
 local nextState=copy(before)
 nextState.realmRaid=ledger
 O.state=nextState
 local ok,err=pcall(O.save)
 if not ok then O.state=before;error(err,0)end
end

local function roll(O,ledger,day)
 if day<=ledger.day then return end
 local stage=ledger.dayResult.stage
 if stage>0 then
  local title='三界讨伐·第'..stage..'阶日结'
  mail(O,ledger,title,R.stageRewards[stage])
 end
 ledger.day=day
 ledger.dayResult=empty()
end

function R.refresh(O)
 local old=checked(O)
 local day=today(O)
 if not old or day<=old.day then return false end
 local ledger=copy(old);ledger.mail=copy(old.mail)
 roll(O,ledger,day)
 write(O,ledger)
 return true
end

function R.view(O)
 local day=today(O)
 local ledger=checked(O)or initial(day)
 local past=day<ledger.day
 local result=day>ledger.day and empty() or ledger.dayResult
 return {day=day,serial=ledger.serial,canFight=not past,boss=Combat.boss(day),
  stage=math.min(result.stage+1,#R.stageRewards),highest=ledger.highest,
  stageToday=result.stage,rounds=result.rounds,latest=ledger.latest}
end

local function reinforcement(O,number)
 local lineup,source=Arena.botLineup(O,number-1,2)
 local state=copy(source)
 state.cards=lineup.cards
 state.seed=O.state.seed
 local proxy={state=state}
 function proxy.find(id)
  for _,c in ipairs(lineup.cards)do if c.instID==id then return c end end
 end
 return proxy,{members=lineup.members,leader=lineup.leader}
end

local function better(result,stage,rounds)
 return stage>result.stage or (stage==result.stage and rounds<result.rounds)
end

function R.fight(O,day,serial,party)
 assert(Work.running()or not Work.busy(),'战斗正在结算，请稍候')
 local view=R.view(O)
 assert(day==view.day and serial==view.serial and view.canFight,'三界讨伐进度已刷新')
 assert(R.bonus[party]~=nil,'最多三队接战')
 local stage=view.stage
 local old=checked(O)or initial(day)
 local ledger=copy(old)
 ledger.dayResult=copy(old.dayResult)
 ledger.mail=copy(old.mail)
 roll(O,ledger,day)
 ledger.serial=serial+1
 local latest={stage=stage,day=day,boss=view.boss.id,party=party,records={},rounds=0,won=false}
 local carry
 local damage={}
 for player=1,party do
  Work.check('realm-raid-wave',true)
  local nonce=ledger.serial*4+player
  local owner,team=O,nil
  if player>1 then owner,team=reinforcement(O,player)end
  local enemies=Combat.enemies(O,view.boss,stage,carry)
  local battle,won,report=Arena.battle(owner,{enemies=enemies,realmRaid=R.bonus[party]},nonce,team)
  carry=report.enemies
  damage[player]=report.damage
  latest.rounds=latest.rounds+#battle.rounds
  latest.records[player]={returnMode='realmRaid',name=card_hero_desc[view.boss.id].Name,
   ratingBefore=0,battle=battle,number=player,won=won}
  if won then latest.won=true;break end
 end
 local own=damage[1]or 0
 local total=own
 local top=true
 for _,d in ipairs(damage)do if d>own then top=false end end
 for i=2,#damage do total=total+damage[i]end
 local result=ledger.dayResult
 if latest.won then
  if better(result,stage,latest.rounds)then
   result.stage,result.rounds,result.finishedAt=stage,latest.rounds,Tasks.now(O)
  end
  ledger.highest=math.max(ledger.highest,stage)
  if party>1 and own>0 and top and own*2>=total and result.assistMails<3 then
   result.assistMails=result.assistMails+1
   latest.award='助战贡献奖励'
   mail(O,ledger,'三界讨伐·助战贡献',{10,5,0})
  end
 elseif not result.lossMail then
  result.lossMail=true
  latest.award='首次参与奖励'
  mail(O,ledger,'三界讨伐·首次参与',{10,0,0})
 end
 latest.damage=own
 ledger.latest=latest
 write(O,ledger)
 return latest
end

return R
