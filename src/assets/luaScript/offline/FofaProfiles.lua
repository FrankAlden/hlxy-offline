-- Frozen, original character-series facts. No current account reads in a live battle.
local P={version=1};local C=require('offline/FofaEffectCatalog');local T=require('offline/Tasks')
local Rune=require('offline/RuneEquipment')
local Shared=require('offline/TrumpProfiles')
local function has(a,n)for _,v in ipairs(a or {})do if v==n then return true end end;return false end
local function matches(special,root)
 if not special or not root or root<=0 then return false end
 local catalog=require('offline/RuneCatalog');return catalog.root(special)==catalog.root(root)
end
local function entries(d,resID,stage,special)
 local out={};if d then for i=1,stage do local st=d.stages[i]
  if st.available and(not st.evolvedOnly or has(d.evolvedIDs,resID))then
   for _,e in ipairs(st.effects)do if e.kind~='runeCondition'or matches(special,e.runeRoot)then
    local v=T.clone(e);v.stage=i;out[#out+1]=v
   end end
  end
 end end;return out
end
function P.snapshot(s,c,isolatedRune)
 local F=require('offline/Fofa');local d=C.data[c.resID%1000]
 local stage=d and F.stage(s,c.resID)or 0
 local level=F.info(s,c.resID%1000).level
 local version=1
 local character=c.resID%1000
 local legacy=C.legacyEvolution and C.legacyEvolution[character]
 if legacy then
  if c.resID==21615000+character and level<14 then
   d=legacy
   if stage==3 and level>=d.stages[4].unlock then stage=4 end
  else
   version=2
  end
 end
 local main=card_hero_desc[c.resID]and card_hero_desc[c.resID].Type==1
 local p={version=version,resID=c.resID,instID=c.instID,characterID=c.resID%1000,stage=stage,
  level=level,trumpLevel=F.trumpLevel(s,c.resID%1000*10),rune=isolatedRune or main and Rune.snapshot(s,c.resID%1000)or {hp=0,atk=0,finalDamage=0,finalReduction=0},effects={}}
 p.effects=entries(d,c.resID,stage,p.rune.special)
 p.enabled=#p.effects>0 or p.rune.hp>0 or p.rune.atk>0 or p.rune.finalDamage>0 or p.rune.finalReduction>0 or p.rune.reflection~=nil or require('offline/RuneProfile').active(p.rune)
 p.integrity=Shared.checksum(p)
 return p
end
function P.validate(p,c)
 local function uint(n,max)return type(n)=='number'and n%1==0 and n>=0 and n<=max end
 local legacy=C.legacyEvolution and C.legacyEvolution[p.characterID]
 assert((p.version==1 or p.version==2 and legacy) and p.resID==c.resID and(not c.instID or p.instID==c.instID)
  and p.characterID==c.resID%1000 and uint(p.stage,4)and uint(p.level,16)and uint(p.trumpLevel,10)
  and type(p.effects)=='table'and type(p.rune)=='table','佛法身份快照无效')
 local d=(p.version==1 and legacy)or C.data[p.characterID]
 assert(p.integrity==Shared.checksum(p),'佛法快照完整性校验失败')
 require('offline/RuneReflection').validate(p.rune)
 require('offline/RuneProfile').validate(p.rune)
 -- These are sums of legal rune slots, not single uint32 protocol fields.
 for _,k in ipairs({'hp','atk','finalDamage','finalReduction'})do assert(uint(p.rune[k],9007199254740991),'佛法符文属性无效')end
 assert(p.rune.special==nil or rune_desc[p.rune.special],'佛法符文引用无效')
 local stage=0
 if d and not d.sealed and p.trumpLevel==10 and card_hero_desc[c.resID].Type==1 then
  for i=4,1,-1 do if p.level>=d.stages[i].unlock then stage=i;break end end
 end
 assert(stage==p.stage,'佛法快照阶段不合法')
 -- Compare the exact ordered original stream in place. Former validation
 -- built/copy-checked the entire stream, then copied every item again for a
 -- quadratic search. No checks are skipped: identity, checksum, stage, form,
 -- rune chain, fields, nested values, order, duplicates and omissions remain.
 local n=0
 if d then for i=1,stage do local st=d.stages[i]
  if st.available and(not st.evolvedOnly or has(d.evolvedIDs,c.resID))then
   for _,original in ipairs(st.effects)do
    if original.kind~='runeCondition'or matches(p.rune.special,original.runeRoot)then
     n=n+1;local e=p.effects[n]
     assert(type(e)=='table'and e.stage==i,'佛法快照缺少或扩大原效果')
     for k,v in pairs(original)do assert(Shared.equal(v,e[k]),'佛法原描述数值快照发生改变')end
     for k in pairs(e)do assert(k=='stage'or original[k]~=nil,'佛法快照包含未知效果字段')end
    end
   end
  end
 end end
 local count=0;for k in pairs(p.effects)do count=count+1;assert(type(k)=='number'and k%1==0 and k>=1 and k<=n,'佛法快照效果索引无效')end
 assert(count==n,'佛法快照效果缺失')
 assert(p.enabled==(n>0 or p.rune.hp>0 or p.rune.atk>0 or p.rune.finalDamage>0 or p.rune.finalReduction>0 or p.rune.reflection~=nil or require('offline/RuneProfile').active(p.rune)),'佛法启用标记与效果不一致')
end
-- Private encounter index: validate and detach at every open/restore boundary.
-- Never trust a previously seen public table. Weak keys release with battle units.
local bound=setmetatable({},{__mode='k'});local empty={}
local prepared=setmetatable({},{__mode='k'})
function P.prepare(p,c)
 P.validate(p,c)
 local token={};prepared[token]=T.clone(p);return token
end
local function consume(u,token)
 local facts=prepared[token];prepared[token]=nil
 assert(facts and facts.resID==u.resid and facts.instID==u.instID
  and Shared.equal(facts,u.fofaEffects),'佛法准备快照已变化或已使用')
 return facts
end
function P.validatePrepared(u,token)
 if token then return consume(u,token)end
 return P.validate(u.fofaEffects,{resID=u.resid,instID=u.instID})
end
function P.bind(u,token)
 local facts
 if token then facts=consume(u,token)else
  P.validate(u.fofaEffects,{resID=u.resid,instID=u.instID})
  facts={effects=T.clone(u.fofaEffects.effects),rune=T.clone(u.fofaEffects.rune)}
 end
 local all=facts.effects;local byKind={}
 for _,e in ipairs(all)do local a=byKind[e.kind]or{};byKind[e.kind]=a;a[#a+1]=e end
 bound[u]={all=all,byKind=byKind,rune=facts.rune}
end
function P.rune(u)local b=bound[u];return b and b.rune or u.fofaEffects and u.fofaEffects.rune end
function P.effects(u,kind)
 local b=bound[u];if b then return kind and(b.byKind[kind]or empty)or b.all end
 local out={};for _,e in ipairs(u.fofaEffects and u.fofaEffects.effects or {})do if not kind or e.kind==kind then out[#out+1]=e end end;return out
end
function P.one(u,kind)
 local b=bound[u];if b then return(b.byKind[kind]or empty)[1]end
 return P.effects(u,kind)[1]
end
function P.extraHp(p,hp)
 local fixed=p.rune.hp;local pct=p.rune.version==1 and(p.rune.stats.hpPct or 0)or 0
 for _,e in ipairs(p.effects)do if e.kind=='runeCondition'then fixed=fixed+(e.values.hp or 0);pct=pct+(e.values.finalHpPct or 0)end end
 return fixed+math.floor((hp+fixed)*pct/100)
end
function P.normal(p,h)
 local change=false
 for _,e in ipairs(p.effects)do if e.kind=='normalSwitch'or e.kind=='healing'and e.skill~='ultimate'
  or e.kind=='normalIncrease'or e.kind=='normalBleed'or e.kind=='normalSword'
  or e.kind=='normalHpExtra'and h.ID==21615303 or e.kind=='normalHealLowest' then change=true end end
 local skill=h.FofaNormalSkillID
 if p.version==1 then
  if h.ID==21615200 and C.legacyChangE then skill=C.legacyChangENormal end
  if h.ID==21615213 then skill=0 end
 end
 return change and skill and skill>0 and skill or h.NormalSkillID
end
function P.displayHp(s,c,hp)
 local F=require('offline/Fofa');local d=C.data[c.resID%1000]
 local stage=d and F.stage(s,c.resID)or 0
 local main=card_hero_desc[c.resID]and card_hero_desc[c.resID].Type==1
 -- v79: 同 CardObject，这里原来每次读生命都重建符文快照；改为取缓存标量，结果等价：
 -- 非主角或没有符文时 version 为 nil、hp=0、pct=0、special=nil，与原来的 {hp=0} 完全一致。
 local runeVersion,runeHp,runeHpPct,runeAtkPct,runeSpecial
 if main then runeVersion,runeHp,runeHpPct,runeAtkPct,runeSpecial=Rune.scalars(s,c.resID%1000)
 else runeVersion,runeHp,runeHpPct=0,0,0 end
 local fixed,pct=runeHp,runeHpPct
 if d then for i=1,stage do local st=d.stages[i]
  if st.available and(not st.evolvedOnly or has(d.evolvedIDs,c.resID))then
   for _,e in ipairs(st.effects)do if e.kind=='runeCondition'and matches(runeSpecial,e.runeRoot)then
    fixed=fixed+(e.values.hp or 0);pct=pct+(e.values.finalHpPct or 0)
   end end
  end
 end end
 -- hp is the original UI value with existing rune HP; extraHp expects that
 -- term removed before its single final-percent operation.
 return fixed+math.floor((hp-runeHp+fixed)*pct/100)-runeHp
end
return P
