-- Local settlement of original activity protocols. Server probabilities were
-- not shipped in the APK: fortune uses a uniform original min/max range;
-- the book house grants six ordinary books plus one configured featured book.
local A={};local p=card_cs_pb
local tiers={{100,488},{500,1888},{1500,4188},{4000,10888},{10000,22888},{20000,46888},{40000,68888}}
local function state(O)
 local s=O.state.localActivities
 if not s then s={fortune=0,bookDraws=0,freeBookUsed=0,bookDay=require('offline/Tasks').day(require('offline/Tasks').now(O))};O.state.localActivities=s end
 local day=require('offline/Tasks').day(require('offline/Tasks').now(O))
 if day>s.bookDay then s.bookDay=day;s.freeBookUsed=0 end
 -- Older versions only recorded a lifetime count; start the daily policy once.
 if not s.fortuneDay or day>s.fortuneDay then
  s.fortuneDay=day;s.fortune=0
 end
 return s
end
function A.login(O,counters)
 local s=state(O)
 counters.item[#counters.item+1]={ID=p.COUNTER_TREASURE_FREE_DICE,val=s.freeBookUsed,max=1}
end
function A.bookInfo(O)return state(O)end
function A.fortune(O,cmd)
 local s=state(O);local gain=0
 if cmd==p.GET_TREASURE then
  local row=assert(tiers[s.fortune+1],'今日七次招财已完成')
  assert(O.state.role.tb>=row[1],'招财钻石不足')
  gain=row[1]+O.rand(row[2]-row[1]+1)-1
  require('offline/FeatureEconomy').money(O.state,'tb',gain-row[1]);s.fortune=s.fortune+1
  O.property();O.save()
 end
 O.emit(O.response(p.MISC,'cardMisc',{cmd=cmd,treasureInfo={leftNum=7-s.fortune,getTbNum=gain}}))
end
local ordinary,featured
function A.bookPools()
 if ordinary then return ordinary,featured end
 require('restable/card_scoredesc');require('restable/house_special_award_desc')
 ordinary={};featured={}
 for id in pairs(card_scoredesc)do
  if math.floor(id/1000000)==67 and (id%100==3 or id%100==4)then ordinary[#ordinary+1]=id end
 end
 table.sort(ordinary)
 for _,item in ipairs(house_special_award_desc[1].CardTreasureHouseSpecialAward)do
  if item.ItemID>0 and item.Num>0 and card_scoredesc[item.ItemID]then featured[#featured+1]=item end
 end
 assert(#ordinary>0 and #featured>0,'藏经阁奖励配置缺失')
 return ordinary,featured
end
function A.books(O)
 local s=state(O);local free=s.freeBookUsed==0;local cost=free and 0 or p.PRICE_DICE_TREASURE_TB_1
 assert(O.state.role.tb>=cost,'藏经阁钻石不足')
 local ordinary,featured=A.bookPools();local common,special,changes={},{},{}
 local function grant(id,n,list)
  local key=tostring(id);O.state.scores[key]=(O.state.scores[key]or 0)+n
  changes[id]=O.state.scores[key]
  list[#list+1]={ID=id,Type=p.ENM_RES_CARDDICE_TYPE_SCORE,Num=n}
 end
 for _=1,6 do grant(ordinary[O.rand(#ordinary)],1,common)end
 local item=featured[O.rand(#featured)];grant(item.ItemID,item.Num,special)
 O.state.role.tb=O.state.role.tb-cost
 if free then s.freeBookUsed=1 end
 s.bookDraws=s.bookDraws+1
 for id,value in pairs(changes)do O.emit(O.response(p.SCORE_CHG,'cardChg',{scoreID=id,scoreValue=value}))end
 O.emit(O.response(p.MARKET,'market',{cmd=p.CARD_MARKET_DICE_TREASURE,
  diceTreasureList={CommonUnit=common,SpecialUnit=special,remainFreeTime=1-s.freeBookUsed}}))
 O.emit(O.response(p.MISC,'cardMisc',{cmd=p.UPDATE_COUNTER,
  counters={item={{ID=p.COUNTER_TREASURE_FREE_DICE,val=s.freeBookUsed,max=1}}}}))
 O.property();O.save()
end
return A
