-- Star Dream: ten real hero cards plus ten fragments; featured Dragon pity.
local D={featured=21500215,fragment=63000001,chance=10};local P=card_cs_pb
function D.info(O)
 local s=O.state.dreamBox
 if not s then s={tens=0};O.state.dreamBox=s end
 -- Old generic recruitment draws retain milestone progress, not featured pity.
 if s.featuredPolicy~=1 then s.featuredPolicy=1;s.misses=0;s.featuredWins=0 end
 assert((s.misses==0 or s.misses==1)and type(s.tens)=='number'and s.tens>=0,'星梦宝盒记录无效')
 return s
end
function D.draw(O,cmd)
 assert(cmd==P.CARD_MARKET_DREAM_ACT,'星梦宝盒指令无效')
 local cost=P.PRICE_RECRUIT_TB_10
 assert(O.state.role.tb>=cost,'星梦宝盒钻石不足')
 local s=D.info(O);local won=s.misses>=1 or O.rand(100)<=D.chance
 local pools=require('offline/Recruitment').heroPools(card_hero_desc)
 for _,list in pairs(pools)do for i=#list,1,-1 do if list[i]==D.featured then table.remove(list,i)end end end
 local units,inserts={},{}
 for i=1,10 do
  local id=(won and i==10)and D.featured or require('offline/Recruitment').choose(O,pools)
  local c=O.card(require('offline/PurpleDrops').card(id),1,require('offline/CardInstances').allocate(O.state))
  O.state.cards[#O.state.cards+1]=c
  units[#units+1]={ID=c.instID,Type=P.ENM_RES_CARDDICE_TYPE_CARD,Num=1}
  inserts[#inserts+1]=O.response(P.INSERT,'cardInsert',{card=c})
 end
 local key=tostring(D.fragment);O.state.scores[key]=(O.state.scores[key]or 0)+10
 if won then s.misses=0;s.featuredWins=s.featuredWins+1 else s.misses=s.misses+1 end
 O.state.role.tb=O.state.role.tb-cost;s.tens=s.tens+1
 O.emit(O.response(P.SCORE_CHG,'cardChg',{scoreID=D.fragment,scoreValue=O.state.scores[key]}))
 for _,insert in ipairs(inserts)do O.emit(insert)end
 O.emit(O.response(P.MARKET,'market',{cmd=cmd,cardDices={Unit=units,remainTimes=0},CurPer=100}))
 O.property();O.save({kind='dream',tens=1})
end
function D.showResult(dices)
 LotteryResultLayer.UpdateLotteryUI(LotteryType.Star,P.CARD_MARKET_DREAM_ACT)
end
return D
