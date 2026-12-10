-- User-authorized fixed offline drops where the APK has no server quantity
-- table. This exact list drives previews and final-victory settlement.
local A={version=1}
local function add(out,id,n)
  if id~=0 then
    assert(card_scoredesc[id]and n>0 and n%1==0,'活动奖励配置无效')
    for _,v in ipairs(out)do if v.scoreID==id then return end end
    out[#out+1]={scoreID=id,value=n}
  end
end
function A.items(id)
  require('restable/card_scoredesc');require('restable/card_pworld_info_desc')
  local out={};local p=card_cs_pb
  if id==41309101 then
    add(out,65000002,10);add(out,61260000,20);add(out,p.RUNE_FAIRY_ID,1000)
  elseif id==41309201 then
    add(out,65000001,20);add(out,67000002,20);add(out,p.RUNE_BANGOOD_ID,200)
  elseif require('offline/Fairyland').isMission(id)then
    local rank=require('offline/Fairyland').catalog().missions[id].difficulty
    local n=({2,4,6,8,10})[rank]
    for _,score in ipairs(card_pworld_info_desc[id].AwardId)do
      add(out,score,score==68100001 and n*10 or n)
    end
  else return nil end
  return out
end
function A.name(id)
  local p=card_cs_pb
  if id==p.RUNE_FAIRY_ID then return '仙符'end
  if id==p.RUNE_BANGOOD_ID then return '盘古印'end
  local d=assert(card_scoredesc[id])
  return d.Name~=''and d.Name or(d.Desc~=''and d.Desc or tostring(id))
end
function A.text(id)
  local list=A.items(id);if not list then return nil end
  local parts={};for _,v in ipairs(list)do parts[#parts+1]=A.name(v.scoreID)..'×'..v.value end
  return '通关固定奖励：'..table.concat(parts,'、')..'。战败不发放。'
end
function A.quantity(id,score)
  for _,v in ipairs(A.items(id)or{})do if v.scoreID==score then return v.value end end
end
function A.gate(O,id)
  if id~=41309101 and id~=41309201 then return end
  assert(O.state.role.level>=card_pworld_desc[id].OpenLevel,'东海龙宫90级开放')
  assert(require('offline/Sweeps').remaining(O,id)>0,'该龙宫关卡今日次数已用完')
end
function A.grant(O,id)
  local list=A.items(id);if not list then return nil end
  local items,changes={},{}
  for _,v in ipairs(list)do
    require('offline/FeatureEconomy').score(O.state,v.scoreID,v.value)
    items[#items+1]={scoreID=v.scoreID,value=v.value}
    changes[#changes+1]={scoreID=v.scoreID,scoreValue=O.state.scores[tostring(v.scoreID)]}
  end
  return items,changes
end
function A.install()
  require('restable/card_pworld_info_desc');require('restable/card_scoredesc')
  for _,id in ipairs({41309101,41309201})do
    local d=assert(card_pworld_info_desc[id]);local items=A.items(id)
    d.AwardId={};for _,v in ipairs(items)do d.AwardId[#d.AwardId+1]=v.scoreID end
    while #d.AwardId<6 do d.AwardId[#d.AwardId+1]=0 end
    local text=A.text(id)
    if not d.Info:find(text,1,true)then d.Info=d.Info..'\n'..text end
  end
end
return A
