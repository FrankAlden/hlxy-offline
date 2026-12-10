-- Freeze editable temporary parameters per challenge, independently of saves.
local C={}
local function clone(v)return require('offline/Tasks').clone(v)end
function C.validate(v)
  local current=require('offline/TrumpEffectsRules')
  -- A live pre-v38 challenge retains its original seven-point rule snapshot.
  -- No reshaping, HP refill, or settlement replay is performed during loading.
  if v.revision=='v33-temporary-1'and v.status and #v.status.baiLifestealPercentByLevel==7 then
    current=clone(current);current.status.baiLifestealPercentByLevel={20,30,40,55,70,85,100}
  end
  local function shape(a,b)
    assert(type(a)==type(b),'法宝规则快照字段类型无效')
    if type(a)=='table'then
      for k,x in pairs(b)do shape(a[k],x)end
      for k in pairs(a)do assert(b[k]~=nil,'法宝规则快照含未识别字段')end
    elseif type(a)=='number'then
      assert(a==a and a~=math.huge and a~=-math.huge and math.abs(a)<=2147483647,'法宝规则数值无效')
    end
  end
  shape(v,current)
  assert(v.version==1 and v.probabilityScale==10000 and v.percentageScale==100,'不支持此法宝规则版本')
  assert(v.resistanceMin>=-100 and v.resistanceMax<=99 and v.resistanceMin<=v.resistanceMax)
  assert(v.dodgeMax>=0 and v.dodgeMax<=99 and v.criticalBasePercent>=100 and v.criticalBasePercent<=500)
  for k,n in pairs(v.status)do
    if k:match('Duration$')then assert(n%1==0 and n>=1 and n<=(k=='sealDuration'and 2147483647 or 30))end
    if k:match('Percent$')then assert(n>=0 and n<=300)end
  end
  for _,list in ipairs({v.group.hpAttackPercent,v.group.statPoints,v.status.baiLifestealPercentByLevel})do
    local last=0;for _,n in ipairs(list)do assert(n>=last and n<=100);last=n end
  end
  return true
end
function C.snapshot()local v=clone(require('offline/TrumpEffectsRules'));C.validate(v);return v end
function C.attach(saved)
  if not saved.rules then assert(saved.round==0,'旧法宝缓存缺少规则快照，请重新挑战');saved.rules=C.snapshot()end
  C.validate(saved.rules);return saved.rules
end
return C
