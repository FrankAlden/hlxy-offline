-- Local Moonlight Box. The original screen and card-dice animation consume this
-- response; only the draw ledger and settlement live here.
local M={}
local P=card_cs_pb
local GOD=21500309
local function ledger(O)
  local s=O.state.moonBox
  if not s then s={light=0,tens=0,singles=0,freeAt=0};O.state.moonBox=s end
  return s
end
local function counter(O,s,id,value,max)
  return O.response(P.MISC,'cardMisc',{cmd=P.UPDATE_COUNTER,
    counters={item={{ID=id,val=value,max=max}}}})
end
function M.login(O,counters)
  local s=ledger(O)
  counters.item[#counters.item+1]={ID=P.COUNTER_GOD_LIGHTNUM,val=s.light,max=4}
  counters.item[#counters.item+1]={ID=P.COUNTER_GOD_ONETIMES,val=s.singles,max=P.GOD_GOODCARD_LIMIT}
  return {godID=GOD,FreeGodTime=s.freeAt}
end
function M.draw(O,cmd)
  local s=ledger(O)
  local ten=cmd==P.CARD_MARKET_GOD_10
  assert(ten or cmd==P.CARD_MARKET_GOD_1,'月光宝盒指令无效')
  local now=os.time()
  local free=not ten and now>=s.freeAt
  local cost=free and 0 or (ten and P.PRICE_RECRUIT_TB_10 or P.PRICE_RECRUIT_TB_1)
  assert(O.state.role.tb>=cost,'钻石不足')
  local normal=require('offline/Recruitment').heroPools(card_hero_desc)
  local units,inserts={},{ }
  for i=1,(ten and 10 or 1)do
    local id=(not ten and s.light==4) and GOD or require('offline/Recruitment').choose(O,normal)
    local c=O.card(require('offline/PurpleDrops').card(id),1,require('offline/CardInstances').allocate(O.state))
    O.state.cards[#O.state.cards+1]=c
    units[#units+1]={ID=c.instID,Type=P.ENM_RES_CARDDICE_TYPE_CARD,Num=1}
    inserts[#inserts+1]=O.response(P.INSERT,'cardInsert',{card=c})
  end
  O.state.role.tb=O.state.role.tb-cost
  if ten then
    s.tens=s.tens+1
    if s.light<4 and O.rand(100)<=70 then s.light=s.light+1 end
  else
    s.singles=s.singles+1
    if s.light==4 then s.light=0 end
    if free then s.freeAt=now+P.FREE_GOD_INTERVAL end
  end
  for _,m in ipairs(inserts)do O.emit(m)end
  O.emit(O.response(P.MARKET,'market',{cmd=cmd,lightNum=s.light,
    cardDices={Unit=units,remainTimes=0},CurPer=100,
    OneDiceTimes=s.singles,FreeDiceTime=s.freeAt}))
  O.emit(counter(O,s,P.COUNTER_GOD_LIGHTNUM,s.light,4))
  O.emit(counter(O,s,P.COUNTER_GOD_ONETIMES,s.singles,P.GOD_GOODCARD_LIMIT))
  O.property()
  O.save(ten and {kind='moon',tens=1} or nil)
end
return M
