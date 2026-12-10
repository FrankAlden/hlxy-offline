-- Original character-series training and confirmed CardObject additional stats.
local F={version=1,maxLevel=16,blankBooks={[2]=67007003,[3]=67007004,[4]=67007005,[5]=67007006},
  rules={bookComposeRatio=5,normalSkillSwitch=true,
    unsupported='原包封印角色与未提供的进化形态不开放；符文自身培养和获取入口不在本次范围。'}}
local E=require('offline/FeatureEconomy')
require('restable/fofa_desc');require('restable/fofa_level_desc');require('restable/card_scoredesc')
require('restable/card_trump_desc');require('restable/card_trump_comm_desc');require('restable/card_nimbus_shop_desc')
local function main(id)return math.floor(id/1000000)%10==1 end
function F.character(id)return id%1000 end
function F.owned(s,id)
  for _,where in ipairs({'cards','warehouse'})do for _,c in ipairs(s[where]or {})do
    if main(c.resID)and F.character(c.resID)==id then return true end
  end end;return false
end
function F.trumpLevel(s,id)
  for _,v in ipairs(s.Trump and s.Trump.list or {})do if v.id==id then return v.level end end;return 0
end
function F.info(s,id)
  for _,v in ipairs(s.fofa and s.fofa.list or {})do if v.characterID==id then return v end end
  return {characterID=id,level=0,consumeBook=0}
end
function F.open(s,id)
  local d=fofa_desc[id];return d and d.IsSeal==0 and F.trumpLevel(s,id*10)==10
end
function F.stage(s,resID)
  local id=F.character(resID);if not main(resID)or not F.open(s,id)then return 0 end
  local lv=F.info(s,id).level;for i=4,1,-1 do if lv>=fofa_desc[id].EffectActiveID[i]then return i end end;return 0
end
function F.need(id,level)
  local d=assert(fofa_desc[id],'角色没有佛法配置');assert(E.uint(level)and level<F.maxLevel,'佛法已满级')
  local book=d.Book[math.floor(level/4)+1];local n=fofa_level_desc[level+1].ConsumeNum[d.ConsumeType]
  assert(card_scoredesc[book]and E.uint(n)and n>0,'佛法经书配置无效');return book,n
end
function F.validate(s)
  assert(not s.fofa or(type(s.fofa)=='table'and type(s.fofa.list)=='table'),'佛法存档结构无法确认，已停止操作')
  assert(not s.Trump or(type(s.Trump)=='table'and type(s.Trump.list)=='table'),'法宝存档结构无法确认，已停止操作')
  local seen={}
  for _,v in ipairs(s.fofa and s.fofa.list or {})do
    assert(fofa_desc[v.characterID]and not seen[v.characterID]and E.uint(v.level)and v.level<=F.maxLevel
      and E.uint(v.consumeBook),'佛法存档无效');seen[v.characterID]=true
    if v.level==F.maxLevel then assert(v.consumeBook==0,'满级佛法剩余经书记录无效')
    else local _,n=F.need(v.characterID,v.level);assert(v.consumeBook<n,'佛法部分进度无效')end
  end
  seen={};for _,v in ipairs(s.Trump and s.Trump.list or {})do
    assert(not seen[v.id]and E.uint(v.level)and v.level>0 and
      (card_trump_desc[v.id*1000+v.level]or card_trump_comm_desc[v.id*1000+v.level]),'法宝存档无效');seen[v.id]=true
  end
end
function F.effectText(d,i,resID)return require('offline/FofaEffects').describe(d,i,resID)end
function F.login(s)
  F.validate(s)
  return s.fofa or {list={}},s.Trump or {list={}},s.fofaComposeCount or 0
end
local function setInfo(s,info)
  s.fofa=s.fofa or {list={}}
  for i,v in ipairs(s.fofa.list)do if v.characterID==info.characterID then s.fofa.list[i]=info;return end end
  s.fofa.list[#s.fofa.list+1]=info
end
local function maxPlan(s,info)
  local level,progress=info.level,info.consumeBook
  local books,byID,key={},{},{info.characterID,level,progress}
  while level<F.maxLevel do
    local id,need=F.need(info.characterID,level)
    need=need-progress
    local cost=byID[id]
    local spent=cost and cost.num or 0
    if (s.scores[tostring(id)]or 0)-spent<need then break end
    if not cost then
      cost={id=id,num=0}
      byID[id]=cost
      books[#books+1]=cost
    end
    cost.num=spent+need
    level,progress=level+1,0
  end
  if level==info.level then return nil end
  key[#key+1]=level
  for _,cost in ipairs(books)do key[#key+1]=cost.id..'='..cost.num end
  local firstBook,firstNeed=F.need(info.characterID,info.level)
  return {from=info.level,to=level,books=books,bookID=firstBook,num=firstNeed-info.consumeBook,
    signature=table.concat(key,':')}
end

function F.maxPlan(s,id)
  if not F.owned(s,id) then return nil,'没有对应角色卡牌' end
  if not F.open(s,id) then return nil,'佛法尚未开放，专属法宝需达到10级' end
  local info=F.info(s,id)
  if info.level>=F.maxLevel then return nil,'佛法已满重' end
  local plan=maxPlan(s,info)
  if not plan then return nil,'当前经书不足以升满下一重' end
  return plan
end

local function knownBook(id)
  for _,d in pairs(fofa_desc)do for _,book in ipairs(d.Book)do if book==id then return true end end end
  return false
end
function F.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.fofa
  local batch=E.upgradePlan(req)
  local scope
  if batch then
    scope={scoreIDs={},pointIDs={}}
    for _,cost in ipairs(batch.books)do scope.scoreIDs[#scope.scoreIDs+1]=cost.id end
  end
  E.run(O,req,function()
    local payload={cmd=q.cmd};local s=O.state
    F.validate(s)
    if q.cmd==p.FOFA_LVUP then
      local r=q.lvup;E.count(r.num)
      assert(F.owned(s,r.characterID),'没有对应角色卡牌')
      assert(F.open(s,r.characterID),'佛法尚未开放：对应专属法宝须达到10级，且角色未被封印')
      local old=F.info(s,r.characterID);local id,n=F.need(r.characterID,old.level)
      assert(r.bookID==id,'修炼经书类型不符');assert(r.num<=n-old.consumeBook,'提交经书超过本级所需数量')
      local info={characterID=r.characterID,level=old.level,consumeBook=old.consumeBook+r.num}
      if batch then
        local plan=maxPlan(s,old)
        assert(plan and plan.signature==batch.signature and r.bookID==plan.bookID and r.num==plan.num,
          '佛法进度或经书已变化，请重新升级')
        for _,cost in ipairs(plan.books)do E.score(s,cost.id,-cost.num)end
        info.level,info.consumeBook=plan.to,0
      else
        E.score(s,id,-r.num)
        if info.consumeBook==n then info.level=info.level+1;info.consumeBook=0 end
      end
      setInfo(s,info);payload.lvup={info=info}
    elseif q.cmd==p.FOFA_COMPOSE then
      local r=q.compose;E.count(r.count);local d=assert(card_scoredesc[r.bookID],'经书不存在')
      local target=card_scoredesc[r.bookID+1]
      -- v89: 先用原包判据；原包没开放 IsCanCompose 的角色系金帛卷回退到用户授权的白名单。
      --      目标仍是 bookID+1、比例仍是 5，橙阶/材料/无字真经不在白名单里，行为不变。
      local open=knownBook(r.bookID)and d.Type==12 and d.IsCanCompose==1
      if not open then open=(d.Type==12)and require('offline/FofaComposeRules').allows(r.bookID)end
      assert(open and target and target.Type==12
        and target.Color==d.Color+1,'该经书不支持原5换1合成')
      E.score(s,r.bookID,-r.count*F.rules.bookComposeRatio);E.score(s,r.bookID+1,r.count)
      s.fofaComposeCount=(s.fofaComposeCount or 0)+r.count;assert(E.uint(s.fofaComposeCount)and s.fofaComposeCount<=2147483647,'经书合成计数超限')
      payload.compose={bookID1=r.bookID,num1=r.count*F.rules.bookComposeRatio,bookID2=r.bookID+1,num2=r.count,count=s.fofaComposeCount}
    elseif q.cmd==p.FOFA_CHANGE then
      local r=q.change;E.count(r.num,4294967295);local d=assert(card_scoredesc[r.scoreid],'经书不存在')
      local src=F.blankBooks[d.Color]
      assert(knownBook(r.scoreid)and d.Type==12 and src and src~=r.scoreid,'只能按原界面兑换同品质佛法经书')
      E.score(s,src,-r.num);E.score(s,r.scoreid,r.num)
    elseif q.cmd==p.FOFA_DECOMPOSE then
      local r=q.decompose;E.count(r.num,4294967295);local d=assert(card_scoredesc[r.bookID],'经书不存在')
      assert(d.Type==12 and d.DecomposeID>0 and d.DecomposeNum>0 and card_scoredesc[d.DecomposeID],'该经书没有可确认的分解配方')
      E.score(s,r.bookID,-r.num);E.score(s,d.DecomposeID,r.num*d.DecomposeNum)
      payload.decompose={bookID1=r.bookID,num1=r.num,bookID2=d.DecomposeID,num2=r.num*d.DecomposeNum}
    else error('此佛法操作尚未支持')end
    return {type=p.FOFA,field='fofa',payload=payload}
  end,scope)
end
-- These are precisely the flat/all-card and common-trump terms in TrumpLogic.
function F.trumpBonus(s,c)
  local hp,atk,amp=0,0,0
  for _,v in ipairs(s.Trump and s.Trump.list or {})do
    local d=card_trump_desc[v.id*1000+v.level]
    if d then
      hp=hp+d.HpGain;atk=atk+d.AtkGain
      if F.character(c.resID)==F.character(d.HeroID)then amp=d.GainRateAdd/1000 end
    end
  end
  local yin=card_trump_comm_desc[card_cs_pb.TRUMP_C_YIN*1000+F.trumpLevel(s,card_cs_pb.TRUMP_C_YIN)]
  local yang=card_trump_comm_desc[card_cs_pb.TRUMP_C_YANG*1000+F.trumpLevel(s,card_cs_pb.TRUMP_C_YANG)]
  return hp+math.floor(c.hp*(yin and yin.HpGainRate or 0)*(1+amp)/1000),
    atk+math.floor(c.atk*(yang and yang.AtkGainRate or 0)*(1+amp)/1000)
end
function F.ultimate(s,h)
  local stage=F.stage(s,h.ID)
  if h.ID==21615200 and stage==4 and card_active_skill_desc[11740202] then return 11740202 end
  if h.ID==21615406 and stage==4 and card_active_skill_desc[11740611] then return 11740611 end
  if h.ID==21615213 and stage==4 and card_active_skill_desc[11721311] then return 11721311 end
  if stage>=3 and h.FofaUltiSkillID and h.FofaUltiSkillID>0 then return h.FofaUltiSkillID end
  if main(h.ID) and F.trumpLevel(s,F.character(h.ID)*10)==10
    and h.BoundUltiSkillID and h.BoundUltiSkillID>0 then return h.BoundUltiSkillID end
  return h.UltiSkillID
end

function F.snapshot(s,c,profile)
  local h=assert(card_hero_desc[c.resID]);local info=F.info(s,F.character(c.resID))
  local percent=main(c.resID)and assert(fofa_level_desc[info.level]).Percent or 0
  local hp,atk=F.trumpBonus(s,c)
  local trumpLevel=F.trumpLevel(s,F.character(c.resID)*10)
  local ulti=F.ultimate(s,h)
  profile=profile or require('offline/FofaProfiles').snapshot(s,c)
  return {version=3,trumpLevel=trumpLevel,hp=hp+math.floor(c.hp*percent/100),atk=atk+math.floor(c.atk*percent/100),
    skill=require('offline/FofaProfiles').normal(profile,h),ulti=ulti,fofaLevel=info.level}
end
function F.validateSnapshot(c,v)
  local h=assert(card_hero_desc[c.resID]);local d=fofa_desc[F.character(c.resID)]
  local legacyYangjian=c.resID==21615301 and v.version==3 and v.fofaLevel>=13 and v.skill==11100220
  local legacyChangE=c.resID==21615200 and v.version==3 and v.fofaLevel>=d.EffectActiveID[3] and v.skill==11100241
  local normal=v.version==3 and d and v.fofaLevel>=d.EffectActiveID[(v.skill==11740201 or v.skill==11100257)and 4 or 3]
    and v.skill==h.FofaNormalSkillID
  assert((v.version==1 or v.version==2 or v.version==3)and E.uint(v.hp)and E.uint(v.atk)and E.uint(v.fofaLevel)and v.fofaLevel<=F.maxLevel
    and(v.skill==h.NormalSkillID or legacyYangjian or legacyChangE or normal),'本场佛法/法宝属性快照无效')
  local bound=v.version>=2 and main(c.resID)and v.trumpLevel==10 and h.BoundUltiSkillID>0 and v.ulti==h.BoundUltiSkillID
  if v.version>=2 then assert(E.uint(v.trumpLevel)and v.trumpLevel<=10,'法宝快照等级无效')end
  local reincarnate=c.resID==21615406 and v.ulti==11740611 and v.trumpLevel==10 and v.fofaLevel>=14
  local moon=c.resID==21615200 and v.ulti==11740202 and v.trumpLevel==10 and v.fofaLevel>=14
  local compassion=c.resID==21615213 and v.ulti==11721311 and v.trumpLevel==10 and v.fofaLevel>=14
  assert(bound or reincarnate or moon or compassion or v.ulti==h.UltiSkillID or(main(c.resID)and d and v.fofaLevel>=d.EffectActiveID[3]
    and h.FofaUltiSkillID>0 and v.ulti==h.FofaUltiSkillID),'本场佛法技能快照无效')
end
return F
