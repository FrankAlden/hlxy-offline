-- v92: 金身（协议 78）离线实现。
--   JINSHEN_LVUP(1)       通用金身升级：吞噬 jinshen_material_desc 的 9 种材料换经验，金币 = 吞噬XP×100
--   JINSHEN_SPEC_LVUP(2)  特殊金身升级：消耗 舍利×jinshen_spec_lvup_desc.XP + 金币×jinshen_spec_lvup_desc.By
-- 结算口径与客户端 uilogic/jinshen/jinshen_common.lua:102-152 的预览算式逐位一致：
--   逐级吃 jinshen_lvup_desc[level+1].XP、够就进位并扣除、满级(MAX_COMMON)封顶且**保留余量**、金币走 role.by。
-- 材料只认 jinshen_material_desc 里的 9 种；不设人为数量上限，只按"拥有量 + uint32"校验。
-- 特殊金身解锁条件与客户端 JinshenLogic:satisfyCondition 同源：佛法等级 / 对应通用金身等级 / 通关指定关卡。
-- 性能：单次操作 = O(9) 材料 + 最多 MAX_COMMON 次逐级进位；无历史流水、无定时器、不遍历存档。
local J={version=1,confirmed=true,source='offline_v92'}
local E=require('offline/FeatureEconomy')
require('restable/jinshen_lvup_desc')
require('restable/jinshen_material_desc')
require('restable/jinshen_spec_cond_desc')
require('restable/jinshen_spec_lvup_desc')
require('restable/card_scoredesc')

local SHELI_ID=67000002 -- 舍利；客户端常量见 uilogic/fofa/fofa_logic.lua:4（BOOK_SHELI_ID）
local PROF_NUM=9        -- 客户端 JINSHEN_PROF_NUM
local MAX_COMMON=#jinshen_lvup_desc
local MAX_SPEC=#jinshen_spec_lvup_desc
assert(MAX_COMMON>0 and MAX_SPEC>0,'金身等级配置缺失')
assert(card_scoredesc[SHELI_ID],'舍利道具配置缺失')

-- 材料索引：scoreID -> {XP=...,idx=...}；require 时建一次，之后每次操作 O(1)
local MATERIAL,MATERIAL_IDS={},{}
for i=1,#jinshen_material_desc do
  local d=assert(jinshen_material_desc[i],'金身材料配置缺失')
  local id=assert(d.ScoreID,'金身材料缺少 ScoreID')
  assert(not MATERIAL[id],'金身材料配置重复：'..tostring(id))
  assert(card_scoredesc[id],'金身材料不是有效道具：'..tostring(id))
  assert(E.uint(d.XP)and d.XP>0,'金身材料经验配置无效：'..tostring(id))
  MATERIAL[id]={XP=d.XP,idx=i}
  MATERIAL_IDS[#MATERIAL_IDS+1]=id
end

-- 精简通知范围：这两种操作只可能改动这 10 个 score（9 材料 + 舍利）与 role.by
function J.notifyIDs()
  local ids={}
  for i=1,#MATERIAL_IDS do ids[i]=MATERIAL_IDS[i] end
  ids[#ids+1]=SHELI_ID
  table.sort(ids)
  return ids
end
function J.scope()return{scoreIDs=J.notifyIDs(),pointIDs={},newCards={}}end
function J.materialIDs()return MATERIAL_IDS end

local function findItem(list,field,key)
  for i=1,#list do local v=list[i];if v and v[field]==key then return v,i end end
end

-- 与客户端 JinshenCommonUI:getConsumeInfo 内的 getTargetLevel 完全同一算法
-- （客户端 uilogic/jinshen/jinshen_common.lua:117-141）
function J.replay(level,xp,gain)
  if level>=MAX_COMMON then return MAX_COMMON,gain end
  local left=xp+gain
  while true do
    local d=jinshen_lvup_desc[level+1]
    if d==nil then break end
    if left<d.XP then break end
    left=left-d.XP
    level=level+1
    if level>=MAX_COMMON then level=MAX_COMMON;break end
  end
  return level,left
end

-- 通用金身：只读校验 + 结算计划（本函数不改状态）
function J.planCommon(s,r)
  assert(r,'金身升级参数缺失')
  local prof=r.prof
  assert(E.uint(prof)and prof>=1 and prof<=PROF_NUM,'金身职业无效')
  local cur=findItem(s.jinshen and s.jinshen.list or{},'prof',prof)or{prof=prof,level=0,xp=0}
  local level,xp=cur.level,cur.xp
  assert(E.uint(level)and level<=MAX_COMMON,'金身等级数据异常')
  assert(E.uint(xp),'金身经验数据异常')
  assert(level<MAX_COMMON,'该金身已满级')
  local n=#r.list
  assert(n>=1,'请先选择要吞噬的材料')
  assert(n<=#MATERIAL_IDS,'金身材料种类超出配置')
  local consumed,order,totalXP={},{},0
  for i=1,n do
    local it=r.list[i]
    local id,num=it.scoreID,it.scoreValue
    assert(E.uint(id)and MATERIAL[id],'该道具不能用于金身升级')
    assert(E.uint(num)and num>0,'吞噬数量无效')
    local owned=s.scores[tostring(id)]or 0
    local used=(consumed[id]or 0)+num
    assert(E.uint(used)and owned>=used,'金身材料不足')
    assert(E.uint(totalXP+MATERIAL[id].XP*num),'吞噬经验超出协议范围')
    if not consumed[id]then order[#order+1]=id end
    consumed[id]=used
    totalXP=totalXP+MATERIAL[id].XP*num
  end
  assert(totalXP>0,'请先选择要吞噬的材料')
  local money=totalXP*100 -- 客户端 jinshen_common.lua:115
  assert(require('offline/GoldBalance').valid(money),'金币消耗超出精确整数范围')
  assert(s.role.by>=money,'金币不足')
  local target,left=J.replay(level,xp,totalXP)
  assert(E.uint(left),'金身剩余经验超出协议范围')
  return{kind='common',prof=prof,consumed=consumed,order=order,money=money,totalXP=totalXP,
    level=level,xp=xp,target=target,left=left}
end

-- 特殊金身解锁三条件：与客户端 JinshenLogic:isLockedSpecial / satisfyCondition 同源
function J.specialLocked(s,id)
  local cd=jinshen_spec_cond_desc[id]
  if not cd then return true,'特殊金身配置不存在' end
  if cd.IsOpen~=1 then return true,'该特殊金身未开放' end
  local fofa=require('offline/Fofa').info(s,id).level or 0
  if fofa<cd.FofaLevel then return true,'佛法等级不足' end
  local common=findItem(s.jinshen and s.jinshen.list or{},'prof',cd.Prof)
  if not(common and(common.level or 0)>=cd.JinshenLevel)then return true,'对应金身等级不足' end
  if not(require('offline/MissionCatalog').stars(s,cd.MissionID)>0)then return true,'尚未通关指定关卡' end
  return false
end

-- 特殊金身：只读校验 + 结算计划（本函数不改状态）
function J.planSpecial(s,r)
  assert(r,'特殊金身升级参数缺失')
  local id=r.id
  assert(jinshen_spec_cond_desc[id],'特殊金身配置不存在')
  local locked,why=J.specialLocked(s,id)
  assert(not locked,'特殊金身尚未解锁：'..tostring(why))
  local cur=findItem(s.jinshen and s.jinshen.specList or{},'id',id)
  local level=cur and cur.level or 0
  assert(E.uint(level)and level<=MAX_SPEC,'特殊金身等级数据异常')
  assert(level<MAX_SPEC,'该特殊金身已满级')
  local d=assert(jinshen_spec_lvup_desc[level+1],'特殊金身升级配置缺失')
  assert(E.uint(d.XP)and d.XP>0 and E.uint(d.By),'特殊金身升级消耗配置无效')
  assert((s.scores[tostring(SHELI_ID)]or 0)>=d.XP,'舍利不足')
  assert(s.role.by>=d.By,'金币不足')
  return{kind='special',id=id,level=level,target=level+1,sheli=d.XP,money=d.By}
end

function J.plan(O,q)
  assert(q,'金身操作参数缺失')
  if q.cmd==card_cs_pb.JINSHEN_LVUP then return J.planCommon(O.state,q.lvup)end
  assert(q.cmd==card_cs_pb.JINSHEN_SPEC_LVUP,'金身操作类型无效')
  return J.planSpecial(O.state,q.specLvup)
end

-- 回包：list 是**扣除之后的剩余绝对值**，且玩家实际扣掉的每一格都要回一遍
local function replyCommon(p,s)
  local items={}
  for _,id in ipairs(p.order)do
    items[#items+1]={scoreID=id,scoreValue=s.scores[tostring(id)]or 0}
  end
  return{cmd=card_cs_pb.JINSHEN_LVUP,lvup={jinshen={prof=p.prof,level=p.target,xp=p.left},list=items}}
end
local function replySpecial(p)
  return{cmd=card_cs_pb.JINSHEN_SPEC_LVUP,specLvup={jinshen={id=p.id,level=p.target}}}
end

function J.execute(O,req)
  local q=req.msg2s.jinshen
  E.run(O,req,function()
    local p=J.plan(O,q)
    local s=O.state
    s.jinshen=s.jinshen or{}
    s.jinshen.list=s.jinshen.list or{}
    s.jinshen.specList=s.jinshen.specList or{}
    local payload
    if p.kind=='common' then
      for _,id in ipairs(p.order)do E.score(s,id,-p.consumed[id])end
      E.money(s,'by',-p.money)
      local item=findItem(s.jinshen.list,'prof',p.prof)
      if item then item.level=p.target;item.xp=p.left
      else s.jinshen.list[#s.jinshen.list+1]={prof=p.prof,level=p.target,xp=p.left}end
      payload=replyCommon(p,s)
    else
      E.score(s,SHELI_ID,-p.sheli)
      E.money(s,'by',-p.money)
      local item=findItem(s.jinshen.specList,'id',p.id)
      if item then item.level=p.target
      else s.jinshen.specList[#s.jinshen.specList+1]={id=p.id,level=p.target}end
      payload=replySpecial(p)
    end
    return{type=card_cs_pb.JINSHEN,field='jinshen',payload=payload}
  end,J.scope())
end

-- 旧档兼容/自愈：只在 jinshen 已存在时修正明显越界的条目（不创建字段、不删除字段本身）
function J.migrate(s)
  local j=s.jinshen
  if j==nil then return false end
  assert(type(j)=='table','金身存档无效')
  if type(j.list)~='table'then j.list={}end
  if type(j.specList)~='table'then j.specList={}end
  local changed=false
  local seen={}
  for i=#j.list,1,-1 do
    local v=j.list[i]
    if type(v)~='table'or not(E.uint(v.prof)and v.prof>=1 and v.prof<=PROF_NUM)or seen[v.prof]then
      table.remove(j.list,i);changed=true
    else
      seen[v.prof]=true
      local lv=E.uint(v.level)and math.min(v.level,MAX_COMMON)or 0
      local xp=E.uint(v.xp)and v.xp or 0
      if lv~=v.level or xp~=v.xp then v.level=lv;v.xp=xp;changed=true end
    end
  end
  seen={}
  for i=#j.specList,1,-1 do
    local v=j.specList[i]
    if type(v)~='table'or not(E.uint(v.id)and jinshen_spec_cond_desc[v.id])or seen[v.id]then
      table.remove(j.specList,i);changed=true
    else
      seen[v.id]=true
      local lv=E.uint(v.level)and math.min(v.level,MAX_SPEC)or 0
      if lv~=v.level then v.level=lv;changed=true end
    end
  end
  return changed
end

return J
