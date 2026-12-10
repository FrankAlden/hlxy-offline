-- Stable synthetic shop rows shared by local settlement and original shop UI.
require('restable/card_exshop_desc')
require('restable/card_hero_desc')
local C={version=2,allowedArm={},allowedHavoc={},ids={}}
local template=assert(card_exshop_desc[3107])
local function add(id,shop,group,hero,count,price,currency)
  assert(not card_exshop_desc[id], '商店编号冲突')
  local h=assert(card_hero_desc[hero]);local d={};for k,v in pairs(template)do d[k]=v end
  d.ID=id;d.ShopType=shop;d.AwdType=group;d.ItemResID=hero;d.Num=count;d.Star=h.Star
  d.CurrencyType=currency;d.Currency=price;d.Name=h.Name..'×'..count
  d.Desc=h.Name..'×'..count..'，售价'..price..(currency==card_cs_pb.CURRENCY_TB and '钻石' or '天宫点')..'。'
  card_exshop_desc[id]=d;C.ids[id]=true;if shop==card_cs_pb.EXSHOP_ARM then C.allowedArm[id]=true end
end
local purple,orange={},{}
for id,h in pairs(card_hero_desc)do
  local family=math.floor(id/1000000)
  if (family==21 or family==22) and (h.Type==1 or h.Type==2) and h.StrenLevel==0
    and h.InitHP>1 and h.InitAtk>1 and h.AvatarID~=0 and h.MaxLevel>1 then
    if h.Star==5 and h.HasGoldenBox==1 then purple[#purple+1]=id end
    if h.Star==6 then orange[#orange+1]=id end
  end
end
table.sort(purple);table.sort(orange);assert(#purple>0 and #orange>0,'卡牌商店缺少可用配置')
for group=1,6 do for i,id in ipairs(purple)do add(97000000+group*1000+i,card_cs_pb.EXSHOP_ARM,group,id,1,100,card_cs_pb.CURRENCY_TB)end end
add(97010001,card_cs_pb.EXSHOP_ARM,7,24500402,10,150,card_cs_pb.CURRENCY_TB)
add(97010002,card_cs_pb.EXSHOP_ARM,8,24600404,10,150,card_cs_pb.CURRENCY_TB)
for group=1,6 do for i,id in ipairs(orange)do add(97020000+group*1000+i,card_cs_pb.EXSHOP_HAVOC,100+group,id,1,100,card_cs_pb.CURRENCY_HAVOCPOINT)end end
add(97030001,card_cs_pb.EXSHOP_HAVOC,107,24500402,10,100,card_cs_pb.CURRENCY_HAVOCPOINT)
add(97030002,card_cs_pb.EXSHOP_HAVOC,108,24600404,10,100,card_cs_pb.CURRENCY_HAVOCPOINT)
-- Keep the v187 rows decodable, then register the revised shelves under new IDs.
C.allowedArm={};C.allowedHavoc={}
local mainsPurple,mainsOrange={},{}
for _,id in ipairs(purple)do if card_hero_desc[id].Type==1 then mainsPurple[#mainsPurple+1]=id end end
for _,id in ipairs(orange)do if card_hero_desc[id].Type==1 then mainsOrange[#mainsOrange+1]=id end end
for group=1,7 do for i,id in ipairs(mainsPurple)do
  local key=97100000+group*1000+i;add(key,card_cs_pb.EXSHOP_ARM,group,id,1,100,card_cs_pb.CURRENCY_TB);C.allowedArm[key]=true
end end
local peach=97110001;add(peach,card_cs_pb.EXSHOP_ARM,8,24600404,10,150,card_cs_pb.CURRENCY_TB);C.allowedArm[peach]=true
for group=1,24 do for i,id in ipairs(mainsOrange)do
  local key=97200000+group*1000+i;add(key,card_cs_pb.EXSHOP_HAVOC,group,id,1,100,card_cs_pb.CURRENCY_HAVOCPOINT);C.allowedHavoc[key]=true
end end
return C
