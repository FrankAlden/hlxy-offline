-- One-time offline preset requested for the standalone max-level build.
-- It uses only rows that already exist in the bundled configuration tables.
local P={version=8,roleLevel=250}

local function sortedKeys(t)
  local out={};for k in pairs(t)do out[#out+1]=k end
  table.sort(out);return out
end

local function maxCards(O,s)
  require('offline/MaxEvolutionForms')
  require('restable/card_hero_desc')
  local best={}
  for id,h in pairs(card_hero_desc)do
    if h.Type==1 and h.Star==6 and h.MaxLevel>1 and h.AvatarID~=0 then
      local character=id%1000;local old=best[character]
      if not old then best[character]=id else
        local a=card_hero_desc[old]
        if h.StrenLevel>a.StrenLevel or h.StrenLevel==a.StrenLevel and
          (h.MaxLevel>a.MaxLevel or h.MaxLevel==a.MaxLevel and id>old)then best[character]=id end
      end
    end
  end
  best[100]=21615100
  -- The protocol reserves instance 1 for FIGHT_BUDDY.  Allocate through the
  -- shared high-water allocator; resetting to zero made Bull (the first card)
  -- indistinguishable from a buddy on TEAM and battle requests.
  s.cards={};s.team={};s.warehouse={}
  local characters={}
  for _,character in ipairs(sortedKeys(best))do
    local id=best[character];local h=assert(card_hero_desc[id])
    local inst=require('offline/CardInstances').allocate(s)
    local c=O.card(id,h.MaxLevel,inst)
    c.hp=math.floor(h.InitHP+h.MaxLevel*h.HPGrow/1000)
    c.atk=math.floor(h.InitAtk+h.MaxLevel*h.AtkGrow/1000)
    c.ultiSkillLv=math.max(1,h.MaxUltiSkillLevel or 1)
    c.leaderSkillID=13999991;c.skillList={13999991};c.activeSkillPos=0
    s.cards[#s.cards+1]=c;characters[character]=true
    require('offline/MainCardProtection').set(s,inst,true)
    if #s.team<5 then s.team[#s.team+1]={instID=inst,arrayPos=#s.team+1,gid=s.role.gid}end
  end
  assert(#s.cards>0,'没有可用的六星主角配置')
  s.leader=s.team[1].instID
  return characters
end

local function maxEquipment(s,characters)
  require('restable/card_collections_desc')
  s.collections={collections={}}
  for _,character in ipairs(sortedKeys(characters))do
    local stage=0
    for n=1,8 do if card_collections_desc[character*10+n]then stage=n end end
    if stage>0 then
      s.collections.collections[#s.collections.collections+1]={id=character,stage=stage,flag=63,
        lvupList={100,100,100,100,100,100},upclassFlag=63}
    end
  end
  require('offline/Equipment').validateState(s)
end

local function clearMissions(s)
  local catalog=require('offline/MissionCatalog').get()
  s.cleared={}
  for ty=1,2 do for _,id in ipairs(catalog.ordered[ty])do s.cleared[tostring(id)]=3 end end
end

local function maxTrumpAndFofa(s)
  require('restable/card_trump_desc');require('restable/card_trump_comm_desc');require('restable/fofa_desc')
  local levels={}
  local function scan(source)
    for _,d in pairs(source)do
      if d.TrumpID and d.TrumpID>0 and d.Level and d.Level>0 then
        levels[d.TrumpID]=math.max(levels[d.TrumpID]or 0,d.Level)
      end
    end
  end
  scan(card_trump_desc);scan(card_trump_comm_desc)
  s.Trump={list={}}
  for _,id in ipairs(sortedKeys(levels))do s.Trump.list[#s.Trump.list+1]={id=id,level=levels[id]}end
  s.fofa={list={}}
  for _,id in ipairs(sortedKeys(fofa_desc))do
    local d=fofa_desc[id]
    if d.IsSeal==0 then s.fofa.list[#s.fofa.list+1]={characterID=id,level=16,consumeBook=0}end
  end
end

local function runeInstance(id,d,inst)
  local level=d.Feature==0 and 1 or d.LevelMax
  local names={'hp','atk','finalHurt','finalHurtReduce'}
  local caps={card_cs_pb.RUNE_LEARN_HP_MAX,card_cs_pb.RUNE_LEARN_ATK_MAX,
    card_cs_pb.RUNE_LEARN_HURT_MAX,card_cs_pb.RUNE_LEARN_HURT_REDUCE_MAX}
  local learned={hp=0,atk=0,finalHurt=0,finalHurtReduce=0}
  if d.CanLearn==1 then for _,kind in ipairs({d.LearnAttrA,d.LearnAttrB})do
    assert(names[kind]and caps[kind],'符文洗练属性配置无效')
    learned[names[kind]]=caps[kind]
  end end
  return{instID=inst,resID=id,level=level,upgradeProb=0,
    attrType=d.AttrType,attrValue=d.AttrGrow*level,
    hp=learned.hp,atk=learned.atk,finalHurt=learned.finalHurt,finalHurtReduce=learned.finalHurtReduce}
end

local function maxRunes(s,characters)
  local preserved={};local high=0;local revision=s.runeRevision or 0
  if s.rune then
    high=require('offline/RuneIndex').validate(s).high
    for _,v in ipairs(s.rune.runeList or{})do preserved[#preserved+1]=v end
    for _,owner in ipairs(s.rune.characterList or{})do
      for _,v in ipairs(owner.list or{})do preserved[#preserved+1]=v end
      if owner.spec and(owner.spec.instID or 0)>0 then preserved[#preserved+1]=owner.spec end
    end
  end
  local C=require('offline/RuneCatalog')
  local wanted={};for _,id in ipairs(require('offline/RequestedRunePreset').ids)do wanted[id]=true end
  local candidates,byRoot={},{ }
  for _,id in ipairs(C.ids())do
    local d=C.get(id);s.scores[tostring(id)]=9999
    if wanted[id]then candidates[#candidates+1]={id=id,d=d}end
    if d.Feature==0 then
      local root=C.root(id);local old=byRoot[root]
      if not old or d.Stage>old.d.Stage or d.Stage==old.d.Stage and d.LevelMax>old.d.LevelMax then
        byRoot[root]={id=id,d=d}
      end
    end
  end
  table.sort(candidates,function(a,b)
    if a.d.LevelMax~=b.d.LevelMax then return a.d.LevelMax>b.d.LevelMax end
    if a.d.Bp~=b.d.Bp then return a.d.Bp>b.d.Bp end
    return a.id<b.id
  end)
  s.rune={runeList=preserved,characterList={},consumeTb=0};local inst=high
  for _,character in ipairs(sortedKeys(characters))do if C.character(character)then
    local owner={characterID=character,list={},bp=0};local attrs,features={},{ }
    local fofa=require('offline/FofaEffectCatalog').data[character]
    if fofa and fofa.rune and byRoot[fofa.rune]then
      local v=byRoot[fofa.rune];inst=inst+1;owner.spec=runeInstance(v.id,v.d,inst)
      owner.bp=owner.bp+(v.d.Bp or 0)
    end
    for _,v in ipairs(candidates)do
      local d=v.d;local n=features[d.Feature]or 0
      if not attrs[d.AttrType]and n<3 then
        inst=inst+1;owner.list[#owner.list+1]=runeInstance(v.id,d,inst)
        attrs[d.AttrType]=true;features[d.Feature]=n+1;owner.bp=owner.bp+(d.Bp or 0)
        if #owner.list==6 then break end
      end
    end
    s.rune.characterList[#s.rune.characterList+1]=owner
  end end
  s.runeNextInstID=inst;s.runeRevision=revision+1
  require('offline/RuneIndex').invalidate(s)
end

local function maxPracticeAndJinshen(s)
  local C=require('offline/PracticeConfig');s.practice={}
  for _,field in ipairs(C.fields)do s.practice[field]=card_cs_pb.PRAC_OPEN_PRACTICE_LV end
  require('restable/jinshen_lvup_desc');require('restable/jinshen_spec_lvup_desc')
  require('restable/jinshen_spec_cond_desc')
  s.jinshen={list={},specList={}}
  for prof=1,9 do s.jinshen.list[#s.jinshen.list+1]={prof=prof,level=#jinshen_lvup_desc,xp=0}end
  for _,id in ipairs(sortedKeys(jinshen_spec_cond_desc))do
    if jinshen_spec_cond_desc[id].IsOpen==1 then
      s.jinshen.specList[#s.jinshen.specList+1]={id=id,level=#jinshen_spec_lvup_desc}
    end
  end
end

local function completeTowerAndHavoc(O,s)
  require('restable/tower_award_desc')
  local Tower=require('offline/TowerMaterials')
  s.towerOffline={version=Tower.version,normal={}}
  for id in pairs(tower_award_desc)do
    s.towerOffline.normal[tostring(id)]={MissionID=id,star=3,FightNum=1,Award=3,DefendIdx=2,Finished=1}
  end
  local Elite=require('offline/EliteTower');local catalog,ids=Elite.catalog()
  s.eliteTower={version=Elite.version,missions={}}
  for _,id in ipairs(ids)do local d=catalog[id]
    s.eliteTower.missions[tostring(id)]={MissionID=id,star=3,FightNum=d.waves,Award=1,
      DefendIdx=d.waves,Finished=1}
  end
  Elite.validate(s)

  local Havoc=require('offline/Havoc');local mapCount=0
  local completed={};for map in pairs(Havoc.maps)do completed[tostring(map)]=true;mapCount=math.max(mapCount,map)end
  local now=os.time();local Tasks=require('offline/Tasks')
  s.havoc={max_map_id=mapCount+1,cur_map_id=0,cur_node_id=1,dieinsts={},
    counter=Havoc.limit(),max_open_map_id=mapCount}
  s.havocOffline={version=Havoc.version,round=1,revision=0,at=now,day=Tasks.day(now),used=0,
    opponents={},claims={},wins={},completed=completed,started=now,battles=0}
  assert(not Havoc.refresh({state=s,testTaskTime=now}),'满通关天宫预设不应需要修复')
  for map=1,mapCount do assert(Havoc.cleared(s,map),'大闹天宫地图未标记通关')end
end

function P.apply(O,s)
  require('restable/card_level_desc');local level=assert(card_level_desc[P.roleLevel],'缺少250级配置')
  s.role.level=P.roleLevel;s.role.xp=0;s.role.leaderShip=level.Leadership
  s.role.bagLimit=level.BagLimit;s.role.frdLimit=level.FrdLimit
  s.role.tb=999999999;s.role.by=999999999;s.role.ap=999999999;s.role.nextApTimer=0
  local characters=maxCards(O,s)
  -- The first sorted card is Bull.  Keeping it as leader makes the original
  -- member picker render it as an unclickable leader cell.  Preserve the five
  -- members but use the second member as the initial leader.
  if s.team[2]then s.leader=s.team[2].instID end
  clearMissions(s);maxTrumpAndFofa(s);maxEquipment(s,characters)
  maxRunes(s,characters);maxPracticeAndJinshen(s)
  require('offline/RequestedRunePreset').migrate(s)
  require('offline/MainCardProtection').migrate(s)
  completeTowerAndHavoc(O,s)
  require('offline/Inventory').index(s)
  require('offline/Fofa').validate(s)
  require('offline/Practice').validate(s)
  require('offline/RuneEquipment').validate(s)
  require('offline/Jinshen').migrate(s)
  require('offline/Assemble').refresh(s)
  s.maxPreset={version=P.version,roleLevel=P.roleLevel}
  require('offline/RequestedPlayerSetup').migrate(s)
  require('offline/FiveHeroCopies').migrate(s)
  return s
end

-- Training-only entry points: never stamp mission/tower/Havoc completion.
function P.roster(O,s)return maxCards(O,s)end
function P.training(s,characters)
 maxTrumpAndFofa(s);maxEquipment(s,characters);maxRunes(s,characters);maxPracticeAndJinshen(s)
end
return P
