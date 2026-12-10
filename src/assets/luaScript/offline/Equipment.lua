-- v30: current equipNew CardScore recipes and character-series collections.
-- ARM is distinct from character COMPOSE. No equipment creates a CardInst.
local Q={version=1,maxStage=8,slots=6,batchWearPosition=6}
local E=require('offline/FeatureEconomy')
local T=require('offline/Tasks')
require('restable/card_scoredesc');require('restable/card_collections_desc')
local names={'Atk','Hp','PhyResist','MagicResist','Hit','Evade','CritChance','Tough','CritHurtHeal'}
local function main(id)return E.uint(id)and math.floor(id/1000000)%10==1 end
local function config(id,stage)
  local d=card_collections_desc[id*10+stage]
  assert(d and d.CollectionsID==id and d.Stage==stage and #d.Arms==Q.slots,'角色装备阶段配置不存在')
  return d
end
local function item(id,full)
  local d=card_scoredesc[id]
  assert(E.uint(id)and d and d.Type==4 and d.ArmType>=1 and d.ArmType<=7,'装备或装备碎片配置无效')
  if full then assert(d.ArmType<7,'装备碎片不能作为完整装备')end
  return d
end
local function bit(flag,pos)return math.floor(flag/2^(pos-1))%2==1 end
local function check(v)
  assert(type(v)=='table'and E.uint(v.id)and E.uint(v.stage)and v.stage>=1 and v.stage<=Q.maxStage,
    '装备培养记录无效，已停止操作')
  config(v.id,v.stage)
  assert(E.uint(v.flag)and v.flag<64 and E.uint(v.upclassFlag or 0)and(v.upclassFlag or 0)<64,'装备位置记录无效')
  assert(v.lvupList==nil or type(v.lvupList)=='table','装备等级记录无效')
  assert(#(v.lvupList or {})<=6,'装备等级位置超出范围')
  for _,n in ipairs(v.lvupList or {})do assert(E.uint(n)and n<=2147483647,'装备等级记录无效')end
end
function Q.validateState(s)
  assert(not s.collections or(type(s.collections)=='table'and type(s.collections.collections)=='table'),
    '装备存档结构无法确认，不能覆盖原记录')
  local seen={};for _,v in ipairs(s.collections and s.collections.collections or {})do
    check(v);assert(not seen[v.id],'角色装备记录重复');seen[v.id]=true
  end
end
function Q.info(s,id)
  Q.validateState(s);config(id,1)
  for _,v in ipairs(s.collections and s.collections.collections or {})do if v.id==id then return v end end
  return {id=id,stage=1,flag=0,lvupList={0,0,0,0,0,0},upclassFlag=0}
end
local function wire(v)
  local out={id=v.id,stage=v.stage,flag=v.flag,lvupList={},upclassFlag=v.upclassFlag or 0}
  for i=1,6 do out.lvupList[i]=(v.lvupList or {})[i]or 0 end;return out
end
local function put(s,v)
  s.collections=s.collections or {collections={}}
  for i,old in ipairs(s.collections.collections)do if old.id==v.id then s.collections.collections[i]=v;return end end
  s.collections.collections[#s.collections.collections+1]=v
end
function Q.login(s)
  Q.validateState(s);local out={collections={}}
  for _,v in ipairs(s.collections and s.collections.collections or {})do out.collections[#out.collections+1]=wire(v)end
  table.sort(out.collections,function(a,b)return a.id<b.id end);return out
end
function Q.owned(s,id)
  for _,where in ipairs({'cards','warehouse'})do for _,c in ipairs(s[where]or {})do
    if main(c.resID)and c.resID%1000==id then return true end
  end end;return false
end
function Q.recipe(id)
  local d=item(id,true);local rows={}
  assert(type(d.MaterialID)=='table'and type(d.MaterialNum)=='table'and E.uint(d.By),'装备合成配置不完整')
  local seen={};for i,mid in ipairs(d.MaterialID)do local n=d.MaterialNum[i]
    assert(E.uint(mid)and E.uint(n),'装备合成材料配置无效')
    if mid~=0 and n~=0 then item(mid);assert(mid~=id and not seen[mid],'装备配方材料循环或重复')
      seen[mid]=true;rows[#rows+1]={id=mid,num=n}
    end
  end
  assert(#rows>0,'此装备没有可确认的原合成配方');return rows,d.By
end
-- Work on a private inventory plan. Missing sub-recipes never partially craft.
function Q.plan(s,id,recursive)
  local inventory=T.clone(s.scores);local total,operations=0,0;local active={}
  local function craft(target,count)
    assert(not active[target],'装备配方存在循环');active[target]=true
    local rows,cost=Q.recipe(target);operations=operations+count
    assert(E.uint(count)and count>0 and operations<=10000,'装备合成请求超出安全范围')
    for _,r in ipairs(rows)do
      local key=tostring(r.id);local needed=r.num*count;assert(E.uint(needed),'装备材料数量超出协议范围')
      local have=inventory[key]or 0
      if have<needed and recursive then craft(r.id,needed-have);have=inventory[key]or 0 end
      assert(have>=needed,'装备合成材料不足：'..tostring(r.id));inventory[key]=have-needed
    end
    total=total+cost*count;require('offline/GoldBalance').check(total)
    local key=tostring(target);inventory[key]=(inventory[key]or 0)+count
    assert(E.uint(inventory[key]),'装备库存超出协议范围');active[target]=nil
  end
  craft(id,1);assert(s.role.by>=total,'金币不足');return inventory,total,operations
end
function Q.execute(O,req)
  local p=card_cs_pb;local a=req.msg2s.arm
  E.run(O,req,function()
    local s=O.state;Q.validateState(s);local result={type=a.type}
    if a.type==p.ARM_OP_SELL then
      assert(a:HasField('sell'),'出售请求缺少物品')
      local sale=a.sell;local d=card_scoredesc[sale.id]
      assert(E.uint(sale.id)and d and E.uint(d.SellPrice)and d.SellPrice>0,'此物品不能出售')
      assert(E.uint(sale.num)and sale.num>0,'出售数量无效')
      assert((s.scores[tostring(sale.id)]or 0)>=sale.num,'出售数量超过库存')
      local gain=d.SellPrice*sale.num;require('offline/GoldBalance').check(gain)
      E.score(s,sale.id,-sale.num);E.money(s,'by',gain)
    elseif a.type==p.ARM_OP_MAKE or a.type==p.ARM_OP_MAKE_ONEKEY then
      assert(a:HasField('make'),'装备合成请求缺少目标')
      local inventory,cost=Q.plan(s,a.make.id,a.type==p.ARM_OP_MAKE_ONEKEY)
      E.money(s,'by',-cost)
      local ids={};for id in pairs(inventory)do ids[#ids+1]=tonumber(id)end;table.sort(ids)
      for _,id in ipairs(ids)do local delta=inventory[tostring(id)]-(s.scores[tostring(id)]or 0)
        if delta~=0 then E.score(s,id,delta)end
      end
    elseif a.type==p.ARM_OP_LVUP or a.type==p.ARM_OP_UPCLASS then
      local levelup=a.type==p.ARM_OP_LVUP;local field=levelup and'lvup'or'upclass'
      assert(a:HasField(field),'装备强化请求不完整');local q=a[field]
      assert(E.uint(q.id)and Q.owned(s,q.id),'未持有该角色系列')
      assert(E.uint(q.pos)and q.pos<6,'装备位置无效')
      local pos=q.pos+1;local v=T.clone(Q.info(s,q.id));local d=config(q.id,v.stage)
      assert(v.stage==Q.maxStage and bit(v.flag,pos),'仅已装配的最高阶装备可强化')
      v.lvupList=wire(v).lvupList;local old=v.lvupList[pos]
      if levelup then
        local n=q.num;assert(E.uint(n)and n>=1 and n<=10,'强化次数须为1到10')
        local enhanced=bit(v.upclassFlag or 0,pos);local cap=enhanced and 100 or 50
        assert(old+n<=cap,'装备达到强化上限，请先突破')
        local stone=({66000001,66000002,66000002,66000003,66000001,66000003})[pos]
        local cost=0;for i=1,n do cost=cost+45+5*(old+i)end
        E.score(s,stone,-cost)
        if old+n>50 then E.score(s,67000002,-(old+n-math.max(old,50)))end
        v.lvupList[pos]=old+n
      else
        assert(old==50 and not bit(v.upclassFlag or 0,pos),'装备须强化50级且尚未突破')
        E.score(s,68200001,-200);E.score(s,67000002,-3)
        v.upclassFlag=(v.upclassFlag or 0)+2^q.pos
      end
      put(s,v);result.pos=q.pos;result.collections=wire(v)
    elseif a.type==p.ARM_OP_WEAR or a.type==p.ARM_OP_UPGRADE then
      local field=a.type==p.ARM_OP_WEAR and 'wear'or 'upgrade'
      assert(a:HasField(field),'装备培养请求缺少角色');local r=a[field]
      assert(E.uint(r.id)and Q.owned(s,r.id),'未持有此角色系列，不能培养装备')
      local v=T.clone(Q.info(s,r.id));local d=config(v.id,v.stage)
      if a.type==p.ARM_OP_WEAR then
        assert(E.uint(r.pos)and r.pos<=Q.batchWearPosition,'装备位置无效')
        if r.pos==Q.batchWearPosition then
          -- Local one-key wear: one transaction, current stage only. Inventory
          -- is consumed through the same account as individual slot requests.
          local count=0
          for pos=1,Q.slots do
            local id=d.Arms[pos]
            if not bit(v.flag,pos)and(s.scores[tostring(id)]or 0)>0 then
              assert(item(id,true).ArmType==pos,'装备部位配置不匹配')
              E.score(s,id,-1);v.flag=v.flag+2^(pos-1);count=count+1
            end
          end
          assert(count>0,'没有可穿的现成装备')
          -- An out-of-slot UPDATE refreshes all six positions and attributes;
          -- -1 is reserved for the existing stage-up animation.
          result.pos=Q.batchWearPosition
        else
          local pos=r.pos+1
          assert(not bit(v.flag,pos),'此位置已经装备');local id=d.Arms[pos];local it=item(id,true)
          assert(it.ArmType==pos,'装备部位配置不匹配');E.score(s,id,-1);v.flag=v.flag+2^r.pos
          result.pos=r.pos
        end
      else
        assert(v.stage<Q.maxStage,'装备已达到原最高阶段');assert(v.flag==63,'本阶段六件装备尚未齐全')
        assert((v.upclassFlag or 0)==0,'旧装备进化记录与阶段不一致，不能猜测重置')
        for _,n in ipairs(v.lvupList or {})do assert(n==0,'旧装备强化记录与阶段不一致，不能猜测重置')end
        config(v.id,v.stage+1);v.stage=v.stage+1;v.flag=0;result.pos=-1
      end
      put(s,v);result.type=p.ARM_OP_UPDATE;result.collections=wire(v)
    else error('此装备入口暂未恢复；本版支持装备合成、一键合成、装配及六件齐全进阶')end
    return {type=p.ARM,field='arm',payload=result}
  end)
end
function Q.attributes(s,id)
  local v=Q.info(s,id);local out={0,0,0,0,0,0,0,0,0}
  local function add(equip,level)
    local d=item(equip,true)
    for i,name in ipairs(names)do assert(E.uint(d[name]),'装备属性配置无效');out[i]=out[i]+d[name]end
    -- Exact EquipModel.getAddAttr; only already-saved level progress is read.
    if d.SetID==8 then
      local pos=d.ArmType;local ix=pos==1 or pos==5
      if ix then out[1]=out[1]+90*level elseif pos==4 or pos==6 then out[2]=out[2]+192*level
      elseif pos==2 then out[3]=out[3]+120*level elseif pos==3 then out[4]=out[4]+120*level end
    end
  end
  for stage=1,v.stage-1 do for _,equip in ipairs(config(id,stage).Arms)do add(equip,0)end end
  for pos,equip in ipairs(config(id,v.stage).Arms)do if bit(v.flag,pos)then add(equip,(v.lvupList or {})[pos]or 0)end end
  for _,n in ipairs(out)do assert(E.uint(n),'装备总属性超出协议范围')end;return out,v
end
function Q.snapshot(s,c)
  local out={version=Q.version,instID=c.instID,resID=c.resID,hp=0,atk=0,attrs={0,0,0,0,0,0,0,0,0}}
  if main(c.resID)and card_collections_desc[(c.resID%1000)*10+1]then
    local attrs,v=Q.attributes(s,c.resID%1000)
    out.attrs=attrs;out.hp=attrs[2];out.atk=attrs[1];out.collection=wire(v)
  end;return out
end
function Q.validate(value,c)
  assert(type(value)=='table'and value.version==Q.version and value.instID==c.instID and value.resID==c.resID,
    '本场装备属性身份快照无效')
  assert(type(value.attrs)=='table'and #value.attrs==9,'本场装备属性快照不完整')
  for _,v in ipairs(value.attrs)do assert(E.uint(v),'本场装备属性快照无效')end
  assert(value.hp==value.attrs[2]and value.atk==value.attrs[1],'本场装备生命/攻击快照错配')
  if value.collection then
    assert(main(c.resID)and value.collection.id==c.resID%1000,'本场装备角色归属错配');check(value.collection)
    local a=Q.attributes({collections={collections={value.collection}}},value.collection.id)
    for i=1,9 do assert(a[i]==value.attrs[i],'本场装备属性与培养快照不符')end
  else for _,v in ipairs(value.attrs)do assert(v==0,'非主角卡不能获得角色装备属性')end end
  return value
end
function Q.validateSnapshot(c,value)return Q.validate(value,c)end
function Q.accept(msg,consumer)
  if not E.accept(msg,consumer)then return false end
  if msg.eno~=0 then return true end
  local a=msg.msg2c.arm
  if a:HasField('collections')then local v=a.collections
    if not E.uint(v.id)or not card_collections_desc[v.id*10+1]then return false end
    local current=Q.info(Offline.state,v.id)
    if current.stage~=v.stage or current.flag~=v.flag or(current.upclassFlag or 0)~=v.upclassFlag then return false end
    for i=1,6 do if((current.lvupList or {})[i]or 0)~=(v.lvupList[i]or 0)then return false end end
  end;return true
end
function Q.release()
  if EquipStateLogic then EquipStateLogic.oneKeyComposeEquips={}end
  if EquipStateUI and EquipStateUI.layer and EquipStateUI.UpdateState then pcall(function()EquipStateUI:UpdateState()end)end
  if CardInfoEquip and CardInfoEquip.layer and CardInfoEquip.tmpResID and CardInfoEquip.UpdateUpgradeBtn then
    pcall(function()CardInfoEquip:UpdateUpgradeBtn(CardInfoEquip.tmpResID%1000)end)
    if CardInfoEquip.UpdateOneKeyButton then pcall(function()CardInfoEquip:UpdateOneKeyButton()end)end
  end
end
return Q
