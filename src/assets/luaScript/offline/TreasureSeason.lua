-- Persistent 30-day local ranking. Lifetime draw progress is never reset.
-- Invoked inside Tasks' existing atomic init/request boundary before disk commit.
local S={version=1,period=30*86400,scoreID=67007006}
local function total(O)return O.state.treasureHunts and O.state.treasureHunts.points or 0 end
local function uint(x)return type(x)=='number'and x>=0 and x%1==0 end
function S.points(O)
 local s=O.state.treasureSeason
 return s and math.max(0,total(O)-s.baseline)or 0
end
function S.ending(O)
 local now=math.floor(require('offline/Tasks').now(O));local s=O.state.treasureSeason
 local ending=s and s.ending or now+S.period
 if now>=ending then ending=ending+(math.floor((now-ending)/S.period)+1)*S.period end
 return ending
end
function S.refresh(O)
 local T=require('offline/Tasks');local now=math.floor(T.now(O));local s=O.state.treasureSeason
 if not s then
  O.state.treasureSeason={version=1,round=1,start=now,ending=now+S.period,baseline=total(O)}
  return true,{}
 end
 assert(s.version==1 and uint(s.round)and s.round>0 and uint(s.start)and s.ending==s.start+S.period and uint(s.baseline),'秘境排行周期记录无效，原记录保留')
 if now<s.ending then return false,{}end
 local points=S.points(O);local rank=require('offline/TreasureRanking').build(O,points,true).myRank
 require('restable/card_market_xunbao_rank_desc')
 local award=points>0 and card_market_xunbao_rank_desc[rank]and card_market_xunbao_rank_desc[rank].SariScroll or 0
 local oldRound=s.round;local steps=math.floor((now-s.ending)/S.period)+1;local notices={}
 if award>0 then
  require('offline/FeatureEconomy').score(O.state,S.scoreID,award)
  notices[1]=O.response(card_cs_pb.SCORE_CHG,'cardChg',{scoreID=S.scoreID,scoreValue=O.state.scores[tostring(S.scoreID)]})
 end
 s.lastSettlement={round=oldRound,start=s.start,ending=s.ending,points=points,rank=rank,count=award,scoreID=S.scoreID,claimed=true}
 s.start=s.ending+(steps-1)*S.period;s.ending=s.start+S.period;s.round=s.round+steps;s.baseline=total(O)
 assert(s.round<=4294967295,'秘境排行轮次超出范围')
 return true,notices
end
return S
