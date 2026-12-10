-- Solo guild using original guild screens/protocol and the real PVE engine.
local G={version=1,auctionSeconds=60}
local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
function G.isMission(id)return type(id)=='number'and math.floor(id/100000)==414 end
-- The original client uses uint32 for guild damage notices. Keep exact Lua
-- ledger values; only bound the legacy display envelope, never HP or progress.
function G.wireDamage(n)
 assert(type(n)=='number'and n>=0 and n%1==0 and n<=9007199254740991,'帮派伤害计数无效')
 return math.min(n,4294967295)
end
function G.displayDamage(id,fallback)
 local g=Offline and Offline.state and Offline.state.localGuild
 local v=g and g.missions[tostring(id)]
 return v and v.hurt or fallback
end
local function config()
 require('restable/card_guilddesc');require('restable/card_guild_contributiondesc')
 require('restable/card_guild_mission_desc');require('restable/card_scoredesc')
end
function G.autoLevel(g)
 local old=g.level
 while card_guilddesc[g.level+1] do
  local cost=card_guilddesc[g.level].Popular
  assert(type(cost)=='number' and cost>0,'帮派升级配置无效')
  if g.popular<cost then break end
  g.popular=g.popular-cost;g.level=card_guilddesc[g.level+1].ID
 end
 return g.level~=old
end
function G.ensure(O,deferSave)
 config();local s=O.state;local changed=false
 if not s.localGuild then
  s.localGuild={version=1,name='单机西游帮',level=15,guildLevel15Version=1,popular=0,contribution=0,usable=0,
   revision=1,created=math.max(0,T.now(O)-86401),missions={},auctions={},records={},nextGoods=0}
  changed=true
 end
 assert(s.localGuild.version==1,'本地帮派存档版本不支持')
 if s.localGuild.guildLevel15Version~=1 then
  assert(card_guilddesc[15],'缺少15级帮派配置')
  s.localGuild.level=15;s.localGuild.guildLevel15Version=1
  s.localGuild.revision=s.localGuild.revision+1;changed=true
 end
 local fixed=false;for _,r in ipairs(s.localGuild.records)do
  if r.goods.type==4 then r.goods.type=card_cs_pb.AWARD_SCORE;fixed=true end
 end
 if fixed then s.localGuild.revision=s.localGuild.revision+1;changed=true end
 -- The requested one-time level does not spend existing popularity on entry.
 -- Subsequent paid donations retain their existing automatic upgrade path.
 if changed and not deferSave then O.save()end
 return s.localGuild
end
function G.record(O,id)
 local g=G.ensure(O);assert(G.isMission(id)and card_guild_mission_desc[id]and card_pworld_desc[id],'帮派副本不存在')
 local k=tostring(id);local v=g.missions[k]
 if not v then v={wave=1,cycle=1,complete=false,hurt=0,health={}};g.missions[k]=v end
 return v
end
function G.gate(O,id)
 local g=G.ensure(O);local d=assert(card_pworld_desc[id]);local v=G.record(O,id)
 if require('offline/BeginnerAccess').enabled(O.state)then return v end
 assert(g.level>=d.OpenLevel,'帮派等级不足，先捐献并升级帮派')
 if d.PrevMissionID and d.PrevMissionID~=0 then assert(G.record(O,d.PrevMissionID).complete,'请先通关前置帮派副本')end
 return v
end
local function money(g,k,n)local v=g[k]+n;assert(E.uint(v),'帮派资源不足或超出范围');g[k]=v end
function G.spendContribution(O,n)
 assert(E.uint(n),'帮贡费用无效');local g=G.ensure(O)
 money(g,'usable',-n);g.revision=g.revision+1
end
function G.biddingInfo(O)
 local g=G.ensure(O);local period=math.floor((T.now(O)+14400)/86400)
 if not g.topBidding or period>g.topBidding.period then
  g.topBidding={period=period,price=0};O.save()
 end
 local price=g.topBidding.price
 return {myGuildPrice=price,myGuildTop=price>0 and 1 or 0,biddingTime=(g.topBidding.period+1)*86400-14400,
  guildGID=price>0 and {{high=0,low=900000001}}or {}}
end
local function status(O,id)
 local g=G.ensure(O);local d=card_pworld_desc[id];local v=G.record(O,id)
 if require('offline/BeginnerAccess').enabled(O.state)then return v.complete and 1 or 0 end
 if g.level<d.OpenLevel or d.PrevMissionID~=0 and not G.record(O,d.PrevMissionID).complete then return 2 end
 return v.complete and 1 or 0
end
function G.missionInfo(O,id)
 local v=G.record(O,id);local d=card_pworld_desc[id]
 return {missionID=id,status=status(O,id),progress=v.complete and 100 or math.floor((v.wave-1)*100/#d.Rounds),
  fightSeq=math.min(v.wave,#d.Rounds),myRank=1,myHurt=G.wireDamage(v.hurt),rankList={{roleGID=T.clone(O.state.role.gid),hurtVal=G.wireDamage(v.hurt)}},
  isAllPermit=1,permitList={},isBossBeingHurt=0}
end
local function auctionList(g)
 local out={};for _,a in ipairs(g.auctions)do if not a.settled then
  out[#out+1]={goodsID=a.id,goods={type=card_cs_pb.AWARD_SCORE,resID=a.resID,num=a.num},createTime=a.created,myPrice=a.bid or 0,canBuy=1,srcID=a.mission}
 end end;return {list=out}
end
local function records(g)
 local own={};for _,r in ipairs(g.records)do if r.own then own[#own+1]=T.clone(r.goods)end end
 local out={};for _,r in ipairs(g.records)do out[#out+1]={goods=r.goods,sellTime=r.time,buyerGID=r.buyer,price=r.price}end
 return {guildRecords=out,myRecords=own}
end
function G.settleAuctions(O)
 local g=G.ensure(O);local changed=false;local notices={};local now=T.now(O)
 for _,a in ipairs(g.auctions)do if not a.settled and now>=a.ends then
  a.settled=true;local won=a.bid~=nil
  if won then
   E.score(O.state,a.resID,a.num)
   notices[#notices+1]=O.response(card_cs_pb.SCORE_CHG,'cardChg',{scoreID=a.resID,scoreValue=O.state.scores[tostring(a.resID)]})
  end
  if won then
  g.records[#g.records+1]={goods={type=card_cs_pb.AWARD_SCORE,resID=a.resID,num=a.num},time=now,price=a.bid,
   own=true,buyer=T.clone(O.state.role.gid)}
  end
  changed=true
 end end
 if changed then g.revision=g.revision+1;O.save();for _,m in ipairs(notices)do O.emit(m)end end
end
function G.info(O,reason)
 G.settleAuctions(O);local g=G.ensure(O);local mids={};for id in pairs(card_guild_mission_desc)do mids[#mids+1]=id end;table.sort(mids)
 local list={};for _,id in ipairs(mids)do list[#list+1]={missionID=id,status=status(O,id),leftTimes=1,maxTimes=1,time2reset=0}end
 local gid={high=0,low=900000001};local own=T.clone(O.state.role.gid)
 return {baseInfo={GuildGID=gid,location=1,name=g.name,level=g.level,popular=g.popular,enounce='本地单机帮派；捐献不限次数；装备竞拍60秒结算',
  membernum=1,membermax=card_guilddesc[g.level].MemberMax,master=own},
  declaration='副本装备进入拍卖；未竞得退还出价帮贡。',members={{GID=own,post=card_cs_pb.GUILD_POST_MASTER,contribution=g.contribution,
  isJoinFight=0,isChallengeGuildBoss=0,isChallengeGuildCopy=1}},joinReqs={},version=g.revision,entertime=g.created,events={},reason=reason or 0,
  mission={nextResetTime=T.now(O)+86400,list=list},auctionList=auctionList(g),auctionRecord=records(g),contributionUsable=g.usable}
end
function G.uiTick()
 local O=Offline;if not O or not O.state or not O.state.localGuild or require('offline/TrustWork').busy()then return end
 for _,a in ipairs(O.state.localGuild.auctions)do if not a.settled and T.now(O)>=a.ends then
  GangModel:getOwnInfo(GangOwnInfoType.Base);return
 end end
end
function G.handles(q)
 if q.type==card_cs_pb.GUILD_BOSS_LIGHT then return true end
 local p=card_cs_pb;return q.type==p.GUILD_DONATE or q.type==p.GUILD_LVUP or q.type==p.GUILD_RESET_MISSION or q.type==p.GUILD_AUCTIION_OFFER or q.type==p.GUILD_TOP_BIDDING
end
function G.describe(q)
 if q.type==card_cs_pb.GUILD_BOSS_LIGHT then return 'guildNineLight',q.type..'/'..q.bossLight.lightID..'/'..q.bossLight.costType end
 local p=card_cs_pb;local a={q.type}
 if q.type==p.GUILD_DONATE then a[#a+1]=q.donate.tb
 elseif q.type==p.GUILD_RESET_MISSION then a[#a+1]=q.resetMission.missionID;a[#a+1]=q.resetMission.costType
 elseif q.type==p.GUILD_AUCTIION_OFFER then a[#a+1]=q.auctionOffer.goodsID;a[#a+1]=q.auctionOffer.price end
 if q.type==p.GUILD_TOP_BIDDING then a[#a+1]=q.topBiddingPrice end
 return 'localGuild',table.concat(a,'/')
end
function G.execute(O,req)
 local n=req.msg2s.guild.type;local p=card_cs_pb
 if n==p.GUILD_BOSS_BASEINFO or n==p.GUILD_BOSS_END or n==p.GUILD_BOSS_ROLEARRAY or n==p.GUILD_BOSS_LIGHT then return require('offline/GuildNine').execute(O,req)end
 local p=card_cs_pb;local q=req.msg2s.guild;local g=G.ensure(O)
 if G.handles(q)then
  return E.run(O,req,function()
   local body={type=q.type};g.revision=g.revision+1
   if q.type==p.GUILD_DONATE then
    local d;for _,v in pairs(card_guild_contributiondesc)do if v.Type==1 and v.Value==q.donate.tb then d=v end end
    assert(d,'只能使用10、100、1000钻石捐献档');E.money(O.state,'tb',-d.Value)
    money(g,'popular',d.Popular);money(g,'contribution',d.Contribution);money(g,'usable',d.Contribution)
    G.autoLevel(g)
    body.donate={tb=O.state.role.tb,popular=g.popular,contribute=g.contribution,contributeAdd=d.Contribution,popularAdd=d.Popular}
   elseif q.type==p.GUILD_LVUP then
    -- Compatibility for the original upgrade button: leveling is automatic now.
    G.autoLevel(g)
    body.levelup={guildLevel=g.level,popular=g.popular}
   elseif q.type==p.GUILD_RESET_MISSION then
    local id=q.resetMission.missionID;local v=G.gate(O,id);assert(v.complete,'副本尚未通关，无需重开')
    local d=card_guild_mission_desc[id]
    if q.resetMission.costType==1 then money(g,'popular',-d.ResetPopu)
    elseif q.resetMission.costType==2 then E.money(O.state,'tb',-d.ResetTb)else error('重开费用类型无效')end
    v.wave=1;v.cycle=v.cycle+1;v.complete=false;v.hurt=0;v.health={};v.stars=nil
    body.resetMission={missionID=id,status=0,leftTimes=1,maxTimes=1}
   elseif q.type==p.GUILD_TOP_BIDDING then
    local info=G.biddingInfo(O);local n=q.topBiddingPrice
    assert(E.uint(n)and n>0,'竞价必须是正整数钻石')
    assert(E.uint(info.myGuildPrice+n),'累计竞价超出范围')
    E.money(O.state,'tb',-n);g.topBidding.price=info.myGuildPrice+n
    info=G.biddingInfo(O);info.guildGID=nil;body.topBidding=info
   else
    G.settleAuctions(O);local a;for _,v in ipairs(g.auctions)do if v.id==q.auctionOffer.goodsID then a=v;break end end
    assert(a and not a.settled and T.now(O)<a.ends,'拍卖已结束');assert(not a.bid,'此物品已出价，不能重复竞拍')
    local price=q.auctionOffer.price;assert(E.uint(price)and price>=card_scoredesc[a.resID].AuctionLimit*a.num,'出价低于底价')
    money(g,'usable',-price);a.bid=price
    body.auctionOffer={goodsID=a.id,price=price,curContriUsable=g.usable}
   end
   return {type=p.GUILD,field='guild',payload=body}
  end)
 end
 local body={type=q.type}
 if q.type==p.GUILD_INFO then body.info=G.info(O,q.info.reason)
 elseif q.type==p.GUILD_MISSION then body.missionInfo=G.missionInfo(O,q.missionInfo.missionID)
 elseif q.type==p.GUILD_END_MISSION then body.endMission={missionID=q.endMission.missionID,awards={by=0,exp=0,tb=0}}
 elseif q.type==p.GUILD_AUCTION_LIST then G.settleAuctions(O);body.auctionList=auctionList(g)
 elseif q.type==p.GUILD_AUCTIION_RECORD_LIST then G.settleAuctions(O);body.auctionRecord=records(g)
 elseif q.type==p.GUILD_QUERY then body.query={type=q.query.type,location=1,page=0,total=1,reason=q.query.reason,guildList={G.info(O,1).baseInfo}}
 elseif q.type==p.GUILD_POPULAR_LIST then
  local gid={high=0,low=900000001}
  body.popularList={list={{GID=gid,popular=g.popular,lastTop=1}},weeklist={{GID=gid,popular=g.popular,lastTop=1}},
   bplist={{GID=gid,value=O.state.role.bp or 0,lastTop=1}}}
 elseif q.type==p.GUILD_TOP_BIDDING_LIST then body.topBiddingList=G.biddingInfo(O)
 elseif q.type==p.GUILD_CHAT_LIST then body.chatList={list={}}
 elseif q.type==p.GUILD_GIFT_BASE then body.giftBase={list={}}
 elseif q.type==p.GUILD_QQ_GROUP_INFO then body.qqGroupInfo={ret=1,qqGroupName=''}
 elseif q.type==p.GUILD_QQ_GROUP_IS_GROUP_MEMBER then body.qqGroupIsMember={isGroupMember=0}
 else error('单机帮派未开放此联网管理功能（请求编号 '..tostring(q.type)..'）')end
 O.emit(O.response(p.GUILD,'guild',body))
end
function G.prepare(O,q,b)
 local v=G.gate(O,q.missionID);local old=O.state.fight
 if old and b and old.serial==b.serial and old.localGuild and old.results[tostring(q.fightCount)]then return old,old.results[tostring(q.fightCount)]end
 assert(not v.complete and q.fightCount==v.wave,'副本波次已改变，请重新进入')
 assert(q.guildMission.continueType==0,'本地帮派每次出战为新挑战，请返回副本界面继续')
 assert(b and b.serial>(O.state.fightSerial or 0),'帮派挑战编号已过期')
 local run={id=q.missionID,serial=b.serial,localGuild=true,freshFormation=true,requests={[tostring(q.fightCount)]=b.fingerprint},cycle=v.cycle,dropVersion=1,hp={},kills={},cards={},results={},stage=0,
  startLevel=O.state.role.level,startXp=O.state.role.xp}
 O.state.fightSerial=run.serial;O.state.fight=run;return run
end
function G.enemy(O,run,u)
 local hp=G.record(O,run.id).health[tostring(u.pos)];if hp then u.hp=math.min(u.maxhp,hp)end
end
function G.equipment(id)
 config();local source=assert(card_scoredesc[id]);if source.ArmType>=1 and source.ArmType<=6 then return id end
 local found
 for key,d in pairs(card_scoredesc)do if d.ArmType>=1 and d.ArmType<=6 and d.AuctionLimit>0 then
  for _,material in ipairs(d.MaterialID or{})do if material==id and(not found or key<found)then found=key end end
 end end
 return assert(found,'副本材料没有对应的成品装备')
end
function G.finish(O,run,result,enemies)
 local g=G.ensure(O);local v=G.record(O,run.id)
 assert(v.cycle==run.cycle and v.wave==result.fightCount and not v.complete,'帮派副本结算已过期')
 local hurt=0;for _,u in ipairs(enemies)do local previous=v.health[tostring(u.pos)]or u.maxhp;hurt=hurt+math.max(0,previous-u.hp);v.health[tostring(u.pos)]=u.hp end
 v.hurt=v.hurt+hurt
 local clean=true;for _,u in ipairs(result.array.selfArray)do if u.lefthp<=0 then clean=false end end
 v.stars=math.min(v.stars or 3,result.winnerCamp==0 and clean and 3 or 2)
 result.starNum=result.winnerCamp==0 and v.stars or 0
 if result.winnerCamp==0 then
  if v.wave==#card_pworld_desc[run.id].Rounds then
   v.complete=true;local resID=G.equipment(card_pworld_desc[run.id].LootScore);local d=assert(card_scoredesc[resID]);assert(d.AuctionLimit and d.AuctionLimit>0,'缺少原版装备竞拍底价')
   g.nextGoods=g.nextGoods+1;local now=T.now(O)
   g.auctions[#g.auctions+1]={id=g.nextGoods,resID=resID,num=1,mission=run.id,created=now,ends=now+G.auctionSeconds,
    cycle=v.cycle}
  else v.wave=v.wave+1;v.health={}end
 end
 g.revision=g.revision+1;run.finished=true;run.stage=result.fightCount;run.results[tostring(result.fightCount)]=T.clone(result)
 result.guildMission={missionID=run.id,curHurt=G.wireDamage(hurt),totalHurt=G.wireDamage(v.hurt),continueBy=0,continueTb=0,continueTimes=0,isWin=result.winnerCamp==0 and 1 or 0,fightCount=result.fightCount}
 run.results[tostring(result.fightCount)]=T.clone(result)
end
return G
