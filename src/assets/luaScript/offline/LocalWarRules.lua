-- Offline activity rules. City material rewards and streak scores are original
-- APK data; world-conquest drops and camp chest frequency are explicit solo rules.
local R={version=1,minLevel=60,modes={
 guild={name='帮派战',guild=true},worldguild={name='跨服帮派战',guild=true},
 camp={name='阵营战'},world={name='群雄逐鹿'},challenge={name='擂台战'},putian={name='普天同庆'}},worldPositions={
 [1001]={646.0,1040.5},
 [1002]={500.5,903.5},
 [1003]={641.0,926.5},
 [1004]={796.5,965.5},
 [1005]={731.0,885.5},
 [1006]={851.0,837.5},
 [1007]={696.0,783.0},
 [1008]={592.0,828.5},
 [1009]={424.0,811.0},
 [1010]={530.0,749.5},
 [1011]={584.5,682.5},
 [1012]={723.0,682.5},
 [1013]={837.5,739.0},
 [1014]={977.0,712.5},
 [1015]={497.5,606.0},
 [2001]={167.0,198.0},
 [2002]={124.5,343.0},
 [2003]={242.5,330.5},
 [2004]={304.0,245.0},
 [2005]={366.0,101.0},
 [2006]={185.0,434.0},
 [2007]={371.0,340.5},
 [2008]={409.0,231.5},
 [2009]={483.5,107.5},
 [2010]={515.5,236.0},
 [2011]={306.0,705.0},
 [2012]={316.0,521.0},
 [2013]={420.0,492.0},
 [2014]={499.0,391.0},
 [2015]={634.5,386.0},
 [3001]={1162.5,179.5},
 [3002]={1032.0,100.5},
 [3003]={1044.0,249.0},
 [3004]={1166.0,363.5},
 [3005]={913.0,105.5},
 [3006]={951.0,229.5},
 [3007]={927.0,348.5},
 [3008]={1044.0,382.5},
 [3009]={1102.0,485.0},
 [3010]={663.0,117.0},
 [3011]={805.0,215.5},
 [3012]={773.0,373.0},
 [3013]={837.0,484.0},
 [3014]={944.0,484.5},
 [3015]={782.5,587.0},
 [4001]={646.5,569.0},
}}
function R.isTournament(key)return key=='challenge'or key=='putian'end
function R.load()
 require('restable/card_guild_fight_city_desc');require('restable/card_guild_fight_continuekill')
 require('restable/card_camp_fight_continuekill');require('restable/world_fight_city')
 require('restable/card_scoredesc')
end
-- Shared participant identities for the 32-place tournament and both rankings.
R.challengeNames={'清风','明月','紫阳','玄真','云海','凌霄','流云','星河','青岚','苍松','寒川','长风','碧霄','望舒','沧浪','天枢','玉衡','摇光','云舟','玄霄','青玄','灵溪','太微','景明','霜华','朝阳','天璇','墨羽','青冥','飞鸿','紫霄'}
function R.mode(key)return assert(R.modes[key],'单机活动不存在')end
function R.targets(key)
 R.load();local out={}
 if R.isTournament(key)then for i=1,5 do out[#out+1]=i end
 elseif key=='camp'then for i=1,4 do out[#out+1]=i end
 elseif key=='world'then
  for id,d in pairs(world_fight_city)do if d.CityType~=0 then out[#out+1]=id end end
 else for id in pairs(card_guild_fight_city_desc)do out[#out+1]=id end end
 table.sort(out);return out
end
function R.target(key,id)
 R.load();R.mode(key)
 if R.isTournament(key)then assert(id>=1 and id<=5 and id%1==0,'擂台轮次无效');return{id=id,name=({'32强赛','16强赛','八强赛','半决赛','决赛'})[id],tier=id}end
 if key=='camp'then assert(id>=1 and id<=4 and id%1==0,'阵营战难度不存在');return {id=id,name=({'黄阶对手','玄阶对手','地阶对手','天阶对手'})[id],tier=id}end
 if key=='world'then local d=assert(world_fight_city[id],'城池不存在');assert(d.CityType>0,'本营不能进攻');return{id=id,name=(id==4001 and '中央王城'or ('据点'..id)),tier=d.CityType}end
 local d=assert(card_guild_fight_city_desc[id],'帮派战城池不存在');return{id=id,name=d.Name,tier=id}
end
function R.scale(key,id)
 local d=R.target(key,id)
 if R.isTournament(key)then return .80+d.tier*.12
 elseif key=='camp'then return .75+d.tier*.15
 elseif key=='world'then return .80+d.tier*.12
 elseif key=='worldguild'then return .95+d.tier*.05
 else return .82+d.tier*.04 end
end
function R.streak(key,n)
 R.load();local t=key=='camp'and card_camp_fight_continuekill or card_guild_fight_continuekill
 return assert(t[math.min(math.max(1,n),50)]).AwardScore
end
function R.rewards(key,id,won,streak)
 R.load();local p=card_cs_pb;local out={}
 local function add(kind,id,num)if num>0 then out[#out+1]={kind=kind,id=id,num=num}end end
 if key=='putian'then return out
 elseif key=='guild'or key=='worldguild'then
  local d=card_guild_fight_city_desc[id]
  add('point',p.POINTS_PRACTICE,won and d.WinPractice or d.FailPractice)
  for _,v in ipairs(d.AwardList)do local n=won and v.WinNum or v.FailNum
   if v.AwardID==2000000 then add('by',0,n*10000)
   elseif v.AwardID==1000000 then add('tb',0,n)
   elseif card_hero_desc[v.AwardID]then add('card',v.AwardID,n)
   else assert(card_scoredesc[v.AwardID],'帮派战奖励资源缺失');add('score',v.AwardID,n)end
  end
  if won then add('point',p.POINTS_GUILDFIGHT,R.streak('guild',streak))end
 elseif R.isTournament(key)then
  if won then add('by',0,50000*id);add('point',p.POINTS_PRACTICE,200*id);add('point',p.POINTS_GUILDFIGHT,R.streak('guild',streak))end
 elseif key=='camp'then
  if won then
   local n=R.streak(key,streak)
   add('point',p.POINTS_CAMPFIGHT,n);add('point',p.POINTS_BOX_ZYZ,1)
  end
 elseif won then
  -- The server settlement table is absent: fixed solo rewards by city tier.
  local n=R.target(key,id).tier
  add('by',0,50000*n);add('point',p.POINTS_PRACTICE,200*n)
  add('score',p.RUNE_FAIRY_ID,100*n)
 end
 return out
end
function R.rewardName(v)
 if v.kind=='by'then return '金币'elseif v.kind=='tb'then return '钻石' end
 if v.kind=='point'then
  local p=card_cs_pb;return ({[p.POINTS_PRACTICE]='神通值',[p.POINTS_GUILDFIGHT]='功勋',
   [p.POINTS_CAMPFIGHT]='阵营积分',[p.POINTS_BOX_ZYZ]='符文宝箱'})[v.id]or '积分'
 elseif v.kind=='card'then return assert(card_hero_desc[v.id]).Name end
 return require('offline/ActivityRewards').name(v.id)
end
function R.rewardText(items)
 local a={};for _,v in ipairs(items)do a[#a+1]=R.rewardName(v)..'×'..string.format('%.0f',v.num)end
 return #a>0 and table.concat(a,'、')or '无资源奖励'
end
function R.help(key)
 if key=='putian'then return '60级开放，随时报名或观战，次数不限。三十二席，三套独立阵容，先胜两局晋级，点击选手头像手动推进。\n'
  ..'保留等级、星级、原生普通技能与必杀、同队基础羁绊和气场。神通、法宝、佛法、金身、图鉴、装备和符文加成不参与。报名时冻结本届三队快照，调整草稿和后续培养用于下届。\n'
  ..'同一角色不可跨三队重复。总有效战力高者第1、3局先手，第2局后手；总战力相同按该队战力，再相同随机。每局独立满血开始，30回合按实际对敌扣血判胜，伤害相同该局后手胜，溢出与治疗不计。\n'
  ..'本届全部结束后按最终档位发日月神灯精华一次：冠军16、亚军12、四强8、八强4、十六强2、三十二强1。不逐轮发资源。\n'
  ..'观战者可在八强赛前助威一位选手，冠军功勋100、其他20，结束自动到账一次。战报回放不重复发奖。'end
 local common='随时可报名、开战，次数不限，不扣体力。使用独立活动阵容，支持同名不同实例。\n'
  ..'所有对手、势力和战况均在本机生成；战报回放不重复发奖。进度和已发奖励保存在原存档中。\n'
 if R.isTournament(key)then return '60级开放，随时报名或观战，不限次数、不扣体力，无报名冷却和阶段等待。赛程由点击头像手动推进。\n'
  ..'报名需设置三个阵容，每队1至5张卡，同一角色不能在三个阵容中重复上阵。每轮A对A、B对B、C对C，先胜两局晋级；总战力高者第1、3局先手，第2局后手。\n'
  ..'30回合未结束时比较伤害，伤害相同双方淘汰。保留32强至冠军的晋级图和各局战报；旧版历史回放不补造缺失的录像。\n'
  ..'未报名的观战者可在八强产生后、八强赛开战前助威一名选手，每届只能选择一次。支持冠军得功勋300，其他已助威者得功勋200，结束时自动到账一次。\n'
  ..'单机胜利奖励：轮次×金币5万、神通值200，另按原连胜表发功勋；失败不发胜利奖励。可免费开始新一届。'
 elseif key=='camp'then return common..'选择青龙或白虎，挑战黄、玄、地、天四档对手；胜利增加本方积分，失败中断连胜。\n'
  ..'胜利积分沿用原连胜表。单机每胜另得1个符文宝箱，每箱出1枚灰阶符文：普通99%、特殊1%，独立450箱特殊保底。可单开或十开，不占原招募免费次数。'
 elseif key=='world'then return common..'选择仙、魔、人阵营，沿原地图道路攻占相邻据点，本营不可进攻。每3次战斗敌军会尝试反攻前线。\n'
  ..'单机固定胜利掉落：城池等级×金币5万、神通值200、仙符100；战败不发材料。可随时开始新战局，保留资源与历史战绩。'
 else return common..'1至8星使用前三支队伍，9星最多五支队伍，每队1至5张卡。同一实例不能加入多队；不同实例的同名角色可以上阵。进入战场后锁定阵容，退出战场可调整。\n'
  ..'双方依次接战，败方下一队迎战胜方当前队。每小场根据存活卡牌战力确定先手；胜方存活卡牌下场回满血，死亡卡牌退出后续战斗。胜方残余阵容继续迎战下一名敌人。\n'
  ..'原九座城池胜败材料及功勋奖励在整场胜负确定后发放一次。可查看保存的分局战报回放。开始新战局或调整阵容后重新出战。'
 end
end
return R
