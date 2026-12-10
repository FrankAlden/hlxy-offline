-- Four permanent offline book offers; old rows remain decodable for shelf migration.
require('restable/card_exshop_desc')
require('restable/card_scoredesc')
local J={version=2,ids={7010,7011,7006,7009},allowed={}}
local template=assert(card_exshop_desc[7006])
for i,id in ipairs(J.ids)do
  local d={};for k,v in pairs(template)do d[k]=v end
  local score=67007002+i;local book=assert(card_scoredesc[score])
  d.ID=id;d.ItemResID=score;d.AwdType=i;d.Num=1000;d.Currency=1000
  d.Name=book.Desc..'×1000'
  d.Desc=book.Desc..'，每组1000本，售价1000钻石。可用于兑换同级别真经。'
  d.Star=i+2
  card_exshop_desc[id]=d;J.allowed[id]=true
end
return J
