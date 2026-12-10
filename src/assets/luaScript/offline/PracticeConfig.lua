-- PRACTICE is account training, distinct from FOFA and TRUMP.
-- Original enums 2/3 are misleading: wire fields + original labels determine order.
local C={version=1,fields={'PhyHurtEff','PhyReduceEff','MagHurtEff','MagReduceEff',
  'HitLv','EvadeLv','CriRadioLv','ToughLv'},names={'万钧之力','金刚不坏','天罡雷法','分身术','定身法','筋斗云','火眼金睛','一气三清'}}
local index,source,exchanges,scoreSource
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
function C.invalidate()index=nil;source=nil;exchanges=nil;scoreSource=nil end
local function build()
 require('restable/card_practice_desc')
 if index and source==card_practice_desc then return end
 local rows={};for i=1,#C.fields do rows[i]={}end
 for _,d in pairs(card_practice_desc)do
  assert(uint(d.PracticeID)and rows[d.PracticeID]and uint(d.Level),'神通配置身份无效')
  assert(not rows[d.PracticeID][d.Level],'神通配置等级重复')
  for _,k in ipairs({'Val','NextVal','PracticeCost','Money','Bp'})do assert(uint(d[k]),'神通配置字段无效：'..k)end
  rows[d.PracticeID][d.Level]={Val=d.Val,NextVal=d.NextVal,PracticeCost=d.PracticeCost,Money=d.Money,Bp=d.Bp}
 end
 for i=1,#C.fields do for level=0,card_cs_pb.PRAC_OPEN_PRACTICE_LV do
  local d=assert(rows[i][level],'神通可修炼范围缺少配置')
  if level<card_cs_pb.PRAC_OPEN_PRACTICE_LV then assert(d.PracticeCost>0 and d.Money>0,'神通升级费用无效')end
 end end
 index=rows;source=card_practice_desc
end
function C.row(id,level)
 build();assert(uint(id)and index[id]and uint(level),'神通类型或等级无效')
 return assert(index[id][level],'神通等级缺少原配置')
end
function C.levels(s)
 local p=s.practice;assert(p==nil or type(p)=='table','神通存档结构无效，未重置')
 if p and next(p)then local known=false;for _,k in ipairs(C.fields)do if p[k]~=nil then known=true end end
  assert(known,'神通存档字段无法识别，未重置')
 end
 local values={}
 for i,k in ipairs(C.fields)do local n=p and p[k];if n==nil then n=0 end
  C.row(i,n);values[i]=n
 end
 return values
end
function C.wire(s)
 local v=C.levels(s);local out={};for i,k in ipairs(C.fields)do out[k]=v[i]end;return out
end
function C.bp(s)
 local result=0;for i,n in ipairs(C.levels(s))do result=result+C.row(i,n).Bp end;return result
end
function C.next(levels)
 -- Original getCurPractice: first entry below the first entry, otherwise 1.
 -- Preserve existing uneven legacy levels; do not rebalance or discard them.
 for i=2,#C.fields do if levels[i]<levels[1]then return i end end;return 1
end
function C.exchangePool()
 require('restable/card_scoredesc')
 if exchanges and scoreSource==card_scoredesc then return exchanges end
 local out={}
 for id,d in pairs(card_scoredesc)do if d.Type==4 and (d.ExchangePractice or 0)>0 and uint(d.ArmType)and d.ArmType>=1 and d.ArmType<=7 then
  assert(uint(id)and uint(d.ExchangePractice),'神通装备兑换配置无效')
  -- Original EquipModel:isEquipFragment consumes ArmType, never item names.
  out[#out+1]={id=id,value=d.ExchangePractice,part=d.ArmType==7}
 end end
 table.sort(out,function(a,b)return a.id<b.id end);exchanges=out;scoreSource=card_scoredesc;return out
end
return C
