-- Original configuration is never edited. Only missing server policies live here.
local R={version=1,roundLimit=30,commonMaps=6,rewardMultiplier=10,
  survivors='full_hp_at_next_separate_battle',enemies='retain_hp_until_node_won_or_round_reset',
  enemyCount=5,playerCount=5, -- original TeamObject CS_CARD_TEAM_MAX_MEMBER_NUM
  selection='uniform_without_replacement_in_same_quality_pool',
  baseLevels={20,30,40,50,60,70,70,75,80,85},stars={3,4,5,5,5,5,6,6,6,6},
  nodeLevelStep=1,nodeLevelEvery=3,resetPeriod='Beijing_midnight',
  sweep='previously_cleared_map_no_deaths_remaining_unclaimed_nodes',
  extras='HavocEquipment_user_approved_map_only_equipment_pools',shopRefreshCost=50,
  shopRefreshHours={9,12,18,21},
  -- Authorized policy: 大闹天宫每日重置次数不限。后端不再用“当天次数用完”拒绝
  -- 合法主动重置；已用次数继续作为真实统计（不靠补次数/清零实现无限）。客户端
  -- 显示与按钮也读取此开关，保证前后端一致。
  unlimitedReset=true}
local pools
function R.pool(star)
  if not pools then
    pools={}
    for id,h in pairs(card_hero_desc)do
      if (h.Type==1 or h.Type==2)and h.StrenLevel==0 and h.MaxLevel>1
        and card_active_skill_desc[h.NormalSkillID]and card_active_skill_desc[h.UltiSkillID]then
        pools[h.Star]=pools[h.Star]or {};table.insert(pools[h.Star],id)
      end
    end
    for _,ids in pairs(pools)do table.sort(ids)end
  end
  return assert(pools[star],'缺少此品质的离线对手候选')
end
function R.random(state,n)
  state.seed=state.seed*48271%2147483647;return state.seed%n+1
end
function R.enemy(map,node,seed)
  local star=assert(R.stars[map],'此难度缺少离线匹配规则')
  local bag={};for _,id in ipairs(R.pool(star))do bag[#bag+1]=id end
  assert(#bag>=R.enemyCount,'对手候选不足')
  local roster={seed=seed,initialSeed=seed,version=R.version,cards={},map=map,node=node}
  local level=R.baseLevels[map]+math.floor((math.ceil(node/2)-1)/R.nodeLevelEvery)*R.nodeLevelStep
  roster.level=level;roster.name='离线守关队 '..map..'-'..math.ceil(node/2)
  for pos=1,R.enemyCount do
    local id=table.remove(bag,R.random(roster,#bag));local h=card_hero_desc[id];local lv=math.min(level,h.MaxLevel)
    local hp=math.floor(h.InitHP+lv*h.HPGrow/1000);local atk=math.floor(h.InitAtk+lv*h.AtkGrow/1000)
    assert(hp>0 and atk>0,'对手原属性配置无效')
    roster.cards[#roster.cards+1]={identity='enemy:'..map..':'..node..':'..pos,camp=1,pos=pos,resid=id,
      level=lv,hp=hp,maxhp=hp,atk=atk,skill=h.NormalSkillID,ulti=h.UltiSkillID,leaderSkillID=h.LeaderSkillID,
      talents=require('offline/CardTalents').snapshot({resID=id},'enemy:'..map..':'..node..':'..pos)}
  end
  return roster
end
return R
