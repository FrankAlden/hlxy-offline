-- v77: original rune containers and protocol, one shared transaction envelope.
local R={};local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
local C=require('offline/RuneCatalog');local I=require('offline/RuneIndex')
local used=setmetatable({},{__mode='k'});local revisions=setmetatable({},{__mode='k'})
local function empty()return{runeList={},characterList={},consumeTb=0}end
function R.character(s,id)return I.get(s).characters[id]end
function R.validate(s)return I.validate(s)end
function R.powerInput(s,cards)
 local out={};for _,c in ipairs(cards)do local ch=c.resID%1000
  if not out[ch]then out[ch]=R.character(s,ch)or false end
 end;return out
end
function R.login(s)R.validate(s);return T.clone(s.rune or empty())end
function R.match(s,ch,root)local c=R.character(s,ch);local v=c and c.spec;return v and(v.instID or 0)>0 and C.root(v.resID)==C.root(root)or false end
function R.snapshot(s,ch)
 local c=R.character(s,ch);local out={hp=0,atk=0,finalDamage=0,finalReduction=0}
 if not c then return out end
 assert(c.characterID==ch,'符文角色索引已变化，须重新校验');I.owner(c)
 if require('offline/RuneRules').confirmed==true then return require('offline/RuneProfile').snapshot(c)end
 -- I.owner above rechecks the selected private inputs -- at most six ordinary slots and one special slot, live selected data
 local function add(v)
  out.hp=out.hp+(v.hp or 0);out.atk=out.atk+(v.atk or 0)
  out.finalDamage=out.finalDamage+(v.finalHurt or 0);out.finalReduction=out.finalReduction+(v.finalHurtReduce or 0)
 end
 for _,v in ipairs(c.list)do add(v)end
 if c.spec and(c.spec.instID or 0)>0 then add(c.spec);out.special=c.spec.resID;out.reflection=require('offline/RuneReflection').config(out.special)end
 return out
end
-- v79: 客户端属性取值的热路径只用到符文快照的几个标量，却每次重建整张快照。
-- 这里按 runeRevision 缓存这些标量；失效口径照 RuneIndex.get：版本 + 容器身份 + 数组长度。
-- 只返回标量，不返回共享表，调用方之间不会互相影响。
local scalarCache=setmetatable({},{__mode='k'})
local function scalarFresh(s,slot)
 if not slot then return false end
 local r=s.rune
 if slot.rev~=(s.runeRevision or 0)or slot.r~=r then return false end
 if r==nil then return true end
 return slot.bag==r.runeList and slot.chars==r.characterList
   and slot.n==#r.runeList and slot.c==#r.characterList
end
function R.scalars(s,ch)
 local slot=scalarCache[s]
 if not scalarFresh(s,slot)then
  local r=s.rune
  slot={rev=(s.runeRevision or 0),r=r,
    bag=r and r.runeList or nil,chars=r and r.characterList or nil,
    n=r and #r.runeList or 0,c=r and #r.characterList or 0,t={}}
  scalarCache[s]=slot
 end
 local v=slot.t[ch]
 if v==nil then
  local snap=R.snapshot(s,ch);local one=snap.version==1
  v={snap.version,snap.hp,one and(snap.stats.hpPct or 0)or 0,
     one and(snap.stats.atkPct or 0)or 0,snap.special}
  slot.t[ch]=v
 end
 return v[1],v[2],v[3],v[4],v[5]
end
-- v84: 存档里背包文本的记忆化指纹。
--  **只依赖容器自身的全部内容**：literal(容器) 的输出本来就是容器内容的纯函数，
--  所以不需要（也不能）读 state.runeRevision —— 指纹函数的入参就是容器表本身。
--  （踩过的坑：一开始写成读 s.runeRevision，但入参是容器，指纹恒为 nil → 永不失效。）
--  序列多项式哈希 mod 2^31-1：双精度下每步精确、对**顺序**敏感（乘法累积位置）。
local function stampOne(v,h)
  h=(h*31+(v.instID or 0))%2147483647
  h=(h*31+(v.resID or 0))%2147483647
  h=(h*31+(v.level or 0))%2147483647
  h=(h*31+(v.upgradeProb or 0))%2147483647
  h=(h*31+(v.attrType or 0))%2147483647
  h=(h*31+(v.attrValue or 0))%2147483647
  h=(h*31+(v.hp or 0))%2147483647
  h=(h*31+(v.atk or 0))%2147483647
  h=(h*31+(v.finalHurt or 0))%2147483647
  h=(h*31+(v.finalHurtReduce or 0))%2147483647
  return h
end
local function runeStamp(r)
  if type(r)~='table' then return 'nil' end
  local h=7
  for i,v in ipairs(r.runeList)do h=stampOne(v,(h*31+i)%2147483647)end
  h=(h*31+#r.runeList)%2147483647
  for i,c in ipairs(r.characterList)do
    h=(h*31+i)%2147483647
    h=(h*31+(c.characterID or 0))%2147483647
    h=(h*31+(c.bp or 0))%2147483647
    local sp=c.spec
    h=(h*31+((sp and sp.instID)or 0))%2147483647
    if sp then h=stampOne(sp,h)end
    for _,v in ipairs(c.list)do h=stampOne(v,h)end
  end
  h=(h*31+#r.characterList)%2147483647
  h=(h*31+(r.consumeTb or 0))%2147483647
  return string.format('%d',h)
end
-- 幂等：每次存档前注册一次也不会丢掉已缓存的文本
function R.memoize(s)
  local r=s and s.rune
  if r then require('offline/SaveCodec').memoize(r,runeStamp)end
  return r
end
local function owner(s,ch,create)
 assert(require('offline/Fofa').owned(s,ch),'角色不存在')
 local c=R.character(s,ch)
 if not c and create then c={characterID=ch,list={},bp=0};s.rune.characterList[#s.rune.characterList+1]=c;I.invalidate(s)end
 assert(c,'角色没有符文');return c
end
local function selected(s,src)
 local p=card_cs_pb
 if src.type==p.RUNE_IN_BAG then local a=I.get(s).bag[src.runeID];assert(a,'背包符文实例不存在');return a.value,nil,a.pos
 elseif src.type==p.RUNE_IN_CHARACTER then
  local c=owner(s,src.characterID,false)
  for i,v in ipairs(c.list)do if v.instID==src.runeID then return v,c,i end end
  if c.spec and c.spec.instID==src.runeID then return c.spec,c,'spec'end
  error('角色未装备此符文实例')
 end
 error('符文来源不合法')
end
local function removeBag(s,pos)table.remove(s.rune.runeList,pos);I.invalidate(s)end
local function allocate(s)
 local n=I.get(s).high+1;assert(E.uint(n),'符文实例编号已用尽');s.runeNextInstID=n;return n
end
local function fit(c,d)
 if d.Feature==0 then assert(not c.spec or(c.spec.instID or 0)==0,'特殊符文槽已有符文，请先卸下');return end
 assert(#c.list<6,'普通符文槽已满');local n=0
 for _,v in ipairs(c.list)do local o=C.get(v.resID);assert(o.AttrType~=d.AttrType,'同属性符文只能装备一个');if o.Feature==d.Feature then n=n+1 end end
 assert(n<3,'同类符文最多装备三个')
end
local function plan(req)
 local q=req.msg2s.rune;local p=card_cs_pb;local ids,seen={},{}
 local function add(id)if id and id>0 and not seen[id]then ids[#ids+1]=id;seen[id]=true end end
 if q.cmd==p.RUNE_WEAR and q.wear.rune.type==p.RUNE_IN_SCORE then add(q.wear.rune.runeID)
 elseif q.cmd==p.RUNE_DECOMPOSE then if q.decompose.rune.type==p.RUNE_IN_SCORE then add(q.decompose.rune.runeID)end
 elseif q.cmd==p.RUNE_DECOMPOSE_BATCH then for _,id in ipairs(C.ids())do local d=C.get(id);if d.Feature~=0 and d.Stage==1 then add(id)end end end
 add(p.RUNE_STONE_ID);add(p.RUNE_FAIRY_ID);add(p.RUNE_BANGOOD_ID)
 table.sort(ids);return{scoreIDs=ids,pointIDs={}}
end
function R.execute(O,req)
 local recruit=require('offline/RuneRecruit')
 if recruit.handles(req.msg2s.rune.cmd)then return recruit.execute(O,req)end
 E.run(O,req,function(binding)
  local s=O.state;local verified=R.validate(s);local p=card_cs_pb;local q=req.msg2s.rune
  assert(binding.runeRevision==(s.runeRevision or 0),'符文状态已改变，请重新操作')
  -- v82: 这里原来紧跟一次索引失效调用，会让下一次读取（owner/allocate…）再做一遍
  -- 全量重校验；而上一行的 R.validate(s) 刚校验过，本行只把 runeNextInstID 对齐到
  -- verified.high（与索引缓存的 x.high 本就相等），数据没变，重扫是多余的。
  -- 安全性：s.rune 原为 nil 时 I.get 的容器身份守卫会自动重扫；动作中途的改动也都
  -- 自带失效（owner/removeBag 的 I.invalidate、末尾的 runeRevision+1 与 R.validate）。
  s.rune=s.rune or empty();s.runeNextInstID=verified.high
  local out,changed={},{};local payload={cmd=q.cmd}
  local function msg(cmd,field,v)out[#out+1]=O.response(p.RUNE,'rune',{cmd=cmd,[field]=T.clone(v)})end
  local function dirty(c)if c then changed[c.characterID]=c end end
  if q.cmd==p.RUNE_WEAR then
   local c=owner(s,q.wear.targetCharacterID,true);local src=q.wear.rune;local v,d
   if src.type==p.RUNE_IN_SCORE then
    d=C.get(src.runeID);fit(c,d)
    local key=tostring(src.runeID);assert((s.scores[key]or 0)>=1,'符文不足')
    v={instID=allocate(s),resID=src.runeID,level=1,upgradeProb=0,attrType=d.AttrType,attrValue=d.AttrGrow,hp=0,atk=0,finalHurt=0,finalHurtReduce=0}
    s.scores[key]=s.scores[key]-1
   elseif src.type==p.RUNE_IN_BAG then local a,pos;v,a,pos=selected(s,src);d=C.get(v.resID);fit(c,d);removeBag(s,pos);msg(p.RUNE_REMOVE,'runeInst',v)
   else error('只能装备库存或背包符文')end
   if d.Feature==0 then c.spec=v else c.list[#c.list+1]=v end;dirty(c)
  elseif q.cmd==p.RUNE_UNWEAR then
   assert(q.rune.type==p.RUNE_IN_CHARACTER,'只能卸下已装备的符文')
   -- v81: 符文背包上限 200。原版只定义了错误码 RUNE_UNWEAR_BAG_IS_FULL，离线后端一直
   -- 没实现，背包可以被无限撑大（实测每 1000 个实例：每次符文操作 +19 ms、每次存档
   -- +7.5 ms、存档体积 +160 KB）。判定必须在任何改动之前；旧存档超过 200 仍可读档、
   -- 战斗与其它功能正常运行，只是先不能再卸下。
   assert(#s.rune.runeList<200,'符文背包已满（上限200），请先分解或装备到其他角色')
   local v,c,pos=selected(s,q.rune);local d=C.get(v.resID)
   if d.Feature==0 then E.money(s,'by',-p.RUNE_UNWEAR_SPEC_COST_BY);c.spec=nil else table.remove(c.list,pos)end
   s.rune.runeList[#s.rune.runeList+1]=v;msg(p.RUNE_INSERT,'runeInst',v);dirty(c)
  elseif q.cmd==p.RUNE_EXCHANGE then
   local a,b=q.exchange.srcCharacterID,q.exchange.dstCharacterID;assert(a~=b,'不能交换相同角色')
   local ca,cb=owner(s,a,true),owner(s,b,true)
   ca.list,cb.list=cb.list,ca.list;ca.spec,cb.spec=cb.spec,ca.spec;ca.bp,cb.bp=cb.bp,ca.bp;dirty(ca);dirty(cb)
  elseif q.cmd==p.RUNE_DECOMPOSE then
   local src=q.decompose.rune;local n=q.decompose.num;assert(E.uint(n)and n>0,'分解数量须为正整数')
   local id,level,v,pos
   if src.type==p.RUNE_IN_SCORE then id=src.runeID;level=1;assert((s.scores[tostring(id)]or 0)>=n,'符文数量不足')
   else assert(src.type==p.RUNE_IN_BAG and n==1,'仅能分解背包单个符文实例');local unused;v,unused,pos=selected(s,src);id=v.resID;level=v.level end
   local stone,fairy=C.decompose(id,level);stone,fairy=stone*n,fairy*n
   E.score(s,p.RUNE_STONE_ID,stone);E.score(s,p.RUNE_FAIRY_ID,fairy)
   if v then removeBag(s,pos);msg(p.RUNE_REMOVE,'runeInst',v)else s.scores[tostring(id)]=s.scores[tostring(id)]-n end
   payload.decompose={decompose={num=n,rune={type=src.type,runeID=src.runeID,characterID=src.characterID}},runeStone=stone,runeFairy=fairy}
  elseif q.cmd==p.RUNE_DECOMPOSE_BATCH then
   local n,stone,fairy=0,0,0
   -- Iterate resource TYPES, never loop once per held unit, even for huge stacks.
   for _,id in ipairs(C.ids())do local d=C.get(id)
    if d.Feature~=0 and d.Stage==1 then local k=tostring(id);local count=s.scores[k]or 0
     assert(E.uint(count),'符文库存无效');if count>0 then local a,b=C.decompose(id,1);n=n+count;stone=stone+a*count;fairy=fairy+b*count;s.scores[k]=0 end
    end
   end
   -- v82: 一键分解同时收走背包里的**灰阶普通**符文实例（原版只清库存堆叠，背包实例
   -- 必须一个个点，旧存档几千个实例没法降下来）。筛选口径与库存那一档完全一致：
   -- Feature~=0（非特殊）、Stage==1（灰阶），并沿用原版「仅40级以下可分解」的限制
   -- —— 已培养(>=40级)的实例一律保留，不动玩家心血。高阶/特殊实例同样不动。
   local keep,bagN={},0
   for _,v in ipairs(s.rune.runeList)do local d=C.get(v.resID)
    if d.Feature~=0 and d.Stage==1 and v.level<40 then
     local a,b=C.decompose(v.resID,v.level);n=n+1;stone=stone+a;fairy=fairy+b;bagN=bagN+1
    else keep[#keep+1]=v end
   end
   if bagN>0 then s.rune.runeList=keep;I.invalidate(s)end
   assert(n>0 and E.uint(n),'没有可一键分解的灰阶普通符文')
   E.score(s,p.RUNE_STONE_ID,stone);E.score(s,p.RUNE_FAIRY_ID,fairy)
   payload.decomposeBatch={num=n,runeStone=stone,runeFairy=fairy}
  elseif q.cmd==p.RUNE_LVUP or q.cmd==p.RUNE_UPCLASS or q.cmd==p.RUNE_LEARN_REFRESH then
   local src=q.cmd==p.RUNE_LVUP and q.upLevel.rune or(q.cmd==p.RUNE_LEARN_REFRESH and q.learnRefresh.rune or q.rune)
   assert(src.type==p.RUNE_IN_CHARACTER,'符文培养须先装备到角色')
   local v,c=selected(s,src);local result=require('offline/RuneTraining').apply(s,q.cmd,q,v,E.upgradePlan(req))
   for k,x in pairs(result)do payload[k]=x end;dirty(c)
  else error('此符文抽取公式尚未确认，未消耗资源')end
  assert(E.uint((s.runeRevision or 0)+1),'符文操作版本已用尽');s.runeRevision=(s.runeRevision or 0)+1
  R.validate(s)
  local chars={};for ch in pairs(changed)do chars[#chars+1]=ch end;table.sort(chars)
  for _,ch in ipairs(chars)do msg(p.RUNE_CHARACTER_UPDATE,'character',changed[ch])end
  for _,m in ipairs(out)do revisions[m]=s.runeRevision end
  if #chars>0 then require('offline/BattlePower').invalidate(s)end
  return{type=p.RUNE,field='rune',payload=payload,messages=out,event={}}
 end,plan(req))
end
local function sameInst(a,b)
 if not a then return not b or(b.instID or 0)==0 end
 if not b then return(a.instID or 0)==0 end
 for _,k in ipairs({'instID','resID','level','upgradeProb','attrType','attrValue','hp','atk','finalHurt','finalHurtReduce'})do
  if(a[k]or 0)~=(b[k]or 0)then return false end
 end
 return true
end
function R.accept(msg)
 if not E.accept(msg,'RuneLogic')or used[msg]then return false end
 local s=Offline.state;local q=msg.msg2c.rune;local p=card_cs_pb
 if revisions[msg]and revisions[msg]~=(s.runeRevision or 0)then return false end
 if q.cmd==p.RUNE_CHARACTER_UPDATE then
  local c=R.character(s,q.character.characterID);if not c then return false end
  if(c.bp or 0)~=(q.character.bp or 0)or not sameInst(c.spec,q.character.spec)or #c.list~=#q.character.list then return false end
  for i,v in ipairs(c.list)do if not sameInst(v,q.character.list[i])then return false end end
 elseif q.cmd==p.RUNE_INSERT or q.cmd==p.RUNE_REMOVE then
  local a=I.get(s).bag[q.runeInst.instID]
  if(q.cmd==p.RUNE_INSERT)~=(a~=nil)then return false end
  if a and not sameInst(a.value,q.runeInst)then return false end
 end
 used[msg]=true;return true
end
return R
