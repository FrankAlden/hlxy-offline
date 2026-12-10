-- Exact gifts described by the original TVIP_AWARD rows, separate from VIP screen gifts.
local V={}
local base={
 [200801]={tier=1,peach=24300400,count=1},[200901]={tier=2,peach=24300400,count=2},
 [201001]={peach=24300400,count=5,by=300000},[201101]={tier=3,peach=24300400,count=3},
 [201201]={tb=300},[201301]={peach=24400401,count=5,by=500000},
 [201401]={peach=24400401,count=10,by=1000000},[201501]={peach=24500402,count=5},
 [201601]={by=5000000},[201701]={tier=4},[201801]={tier=5},[201901]={tier=6,card=21500309}}
function V.level(d)return tonumber(d.AwardDesc:match('^贵族(%d+)'))end
function V.eligible(d,state)local lv=V.level(d);return lv and state.role.vipLevel>=lv or false end
function V.reward(d)
 local lv=V.level(d);if not lv or lv<1 or lv>12 then return nil end
 require('restable/card_scoredesc')
 local rows={};local function add(kind,id,n)rows[#rows+1]={kind=kind,id=id,count=n}end
 local gift=base[d.ID]
 if gift then
  if gift.tier then
   local parts={}
   for id,s in pairs(card_scoredesc)do if s.Type==4 and s.SetID==gift.tier and s.ArmType>=1 and s.ArmType<=6 then
    assert(not parts[s.ArmType],'贵族礼包装备部位不唯一');parts[s.ArmType]=id
   end end
   for pos=1,6 do add('SCORE',assert(parts[pos],'贵族礼包装备配置缺失'),1)end
  end
  if gift.peach then add('CARD',gift.peach,gift.count)end
  if gift.card then add('CARD',gift.card,1)end
  if gift.by then add('BY',0,gift.by)end
  if gift.tb then add('TB',0,gift.tb)end
 elseif d.ID>=202001 and d.ID<=203101 and d.Icon==65030500 then
  local count=tonumber(d.AwardTitle:match('^(%d+)个增长天王法宝精华$'))
  if not count then return nil end
  add('SCORE',65030500,count)
 else return nil end
 return {kind='BUNDLE',items=rows}
end
return V
