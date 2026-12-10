-- v78: bounded recruitment facts, existing score inventory and one transaction.
local N={};local E=require('offline/FeatureEconomy');local T=require('offline/Tasks')
local C=require('offline/RuneCatalog');local R=require('offline/RuneRecruitRules')
local pools,source
local function config()
 assert(R.confirmed==true and R.version==1,'符文抽取规则尚未确认')
 assert(E.uint(R.ordinaryWeight)and E.uint(R.specialWeight)and R.ordinaryWeight>0 and R.specialWeight>0
  and R.ordinaryWeight+R.specialWeight==R.probabilityBase and R.probabilityBase==10000,'符文抽取概率无效')
 assert(R.pityEvery==450 and R.stage==1 and R.source=='卡牌-符文-宝箱'
  and R.pityMode=='replace_at_multiple'and R.countFree==true and R.legacyCounter=='preserve_draw_count'
  and R.paidDailyLimit==50,'未实现的符文抽取策略')
end
function N.pool()
 config();local ids=C.ids()
 if pools and source==ids then return pools end
 source=ids;pools={ordinary={},special={},ids={}}
 for _,id in ipairs(ids)do local d=C.get(id)
  if d.Stage==R.stage and d.PlaceDesc1==R.source then
   assert(card_scoredesc[id],'符文奖励无现有道具账户')
   local a=d.Feature==0 and pools.special or pools.ordinary;a[#a+1]=id;pools.ids[#pools.ids+1]=id
  end
 end
 assert(#pools.ordinary>0 and #pools.special>0,'符文宝箱候选池为空');return pools
end
-- v83: 每日付费次数上限 = 原值(50) 经集中政策放宽（UnlimitedRules.cap=9999）。
-- 前端文案也读这里，避免文案与实际上限不一致。
function N.dailyLimit()return require('offline/UnlimitedRules').runeDrawDailyLimit(R.paidDailyLimit)end
function N.handles(cmd)return cmd==card_cs_pb.RUNE_RECRUIT_TB_1 or cmd==card_cs_pb.RUNE_RECRUIT_TB_10 end
function N.validate(s)
 if s.rune then assert(E.uint(s.rune.consumeTb),'符文累计抽数无效，未重置')end
 local a=s.runeRecruit
 if a then assert(a.version==1 and E.uint(a.day)and E.uint(a.freeUsed)and a.freeUsed<=1
  and E.uint(a.paidUsed)and a.paidUsed<=N.dailyLimit(),'符文宝箱每日记录无效，未重置')end
 local r=s.runeRecruitRandom
 if r then assert(r.version==1 and E.uint(r.state)and r.state>0 and r.state<2147483647 and E.uint(r.draws),'符文宝箱随机记录无效')end
end
function N.refresh(O)
 N.validate(O.state);local a=O.state.runeRecruit
 if a then local day=T.day(T.now(O));if day>a.day then a.day=day;a.freeUsed=0;a.paidUsed=0;return true end end
 return false
end
function N.remaining(O)
 N.validate(O.state);local a=O.state.runeRecruit
 return not a or T.day(T.now(O))>a.day or a.freeUsed==0
end
function N.counter(O)
 return {ID=card_cs_pb.COUNTER_RUNE_DAY_FREE_COUNT_10,val=N.remaining(O)and 0 or 1,max=1}
end
local function random(s,max)
 local r=s.runeRecruitRandom
 if not r then r={version=1,state=R.seed,draws=0};s.runeRecruitRandom=r end
 assert(E.uint(r.state)and r.state>0 and r.state<2147483647,'符文抽取随机种子无效')
 r.state=r.state*48271%2147483647;r.draws=r.draws+1;assert(E.uint(r.draws),'符文抽取随机计数超限')
 return r.state%max+1
end
function N.draw(s)
 local pool=N.pool();local total=s.rune.consumeTb+1;assert(E.uint(total),'符文累计抽数超限')
 local roll=random(s,R.probabilityBase)
 local special=total%R.pityEvery==0 or roll<=R.specialWeight
 local a=special and pool.special or pool.ordinary
 local id=a[random(s,#a)];s.rune.consumeTb=total;E.score(s,id,1)
 return {runeID=id,count=1}
end
function N.apply(O,cmd)
 config();N.validate(O.state);assert(N.handles(cmd),'未知符文抽取请求')
 local s=O.state;assert(s.role.level>=60,'符文功能60级开放');local ten=cmd==card_cs_pb.RUNE_RECRUIT_TB_10
 local a=s.runeRecruit
 if not a then a={version=1,day=T.day(T.now(O)),freeUsed=0,paidUsed=0};s.runeRecruit=a end
 N.refresh(O)
 local free=ten and a.freeUsed==0
 if not ten then assert(a.freeUsed==1,'请先使用免费购买10次')end
 if free then a.freeUsed=1 else
  assert(a.paidUsed<N.dailyLimit(),'今日符文购买次数已用完')
  E.money(s,'tb',-(ten and card_cs_pb.PRICE_RUNE_TB_10 or card_cs_pb.PRICE_RUNE_TB_1));a.paidUsed=a.paidUsed+1
 end
 local out={list={}}
 for i=1,ten and 10 or 1 do out.list[i]=N.draw(s)end
 out.remainFreeNum=1-a.freeUsed;out.consumeTb=s.rune.consumeTb
 return out
end
function N.execute(O,req)
 local ids=N.pool().ids
 return E.run(O,req,function()
  local s=O.state
  N.validate(s)
  s.rune=s.rune or {runeList={},characterList={},consumeTb=0}
  local payload={cmd=req.msg2s.rune.cmd,runeChouJiang=N.apply(O,req.msg2s.rune.cmd)}
  local notice=O.response(card_cs_pb.MISC,'cardMisc',{cmd=card_cs_pb.UPDATE_COUNTER,counters={item={N.counter(O)}}})
  return {type=card_cs_pb.RUNE,field='rune',payload=payload,messages={notice},event={}}
 end,{scoreIDs=ids,pointIDs={}})
end
return N
