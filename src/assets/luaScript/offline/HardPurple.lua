-- Persistent per-mission pity shared by manual clears and all sweep entrances.
local H={limit=100};local cache={}
require('restable/card_elite_loot_card_mission')
function H.pool(id)
 if cache[id]then return cache[id]end
 local out,seen={},{}
 if math.floor(id/100000)%10==2 and card_elite_loot_card_mission[id]then
  for _,wave in ipairs(assert(card_pworld_desc[id]).Rounds)do for _,mid in ipairs(wave.Monsters)do if mid~=0 then
   local card=require('offline/BattleDrops').cardID(mid,id);local h=card_hero_desc[card]
   if h.Star==5 and(h.Type==1 or h.Type==2)and not seen[card]then out[#out+1]=card;seen[card]=true end
  end end end
 end
 table.sort(out);cache[id]=out;return out
end
function H.count(O,id)
 local s=O.state.hardPurple
 if not s then return 0 end
 assert(s.version==1 and type(s.missions)=='table','困难紫卡保底记录无效')
 local n=s.missions[tostring(id)]or 0;assert(type(n)=='number'and n>=0 and n<H.limit and n%1==0,'困难紫卡保底次数无效');return n
end
function H.finish(O,id,cards)
 local pool=H.pool(id);if #pool==0 then return nil end
 local found=false
 for _,v in ipairs(cards)do local h=card_hero_desc[type(v)=='table'and(v.resID or v.cardID)or v]
  if h and h.Star==5 and(h.Type==1 or h.Type==2)then found=true;break end
 end
 local n=H.count(O,id);local forced
 if not found and n+1>=H.limit then forced=pool[O.rand(#pool)];found=true end
 O.state.hardPurple=O.state.hardPurple or{version=1,missions={}}
 O.state.hardPurple.missions[tostring(id)]=found and 0 or n+1
 return forced
end
function H.query(O)
 local list={};local S=require('offline/Sweeps');local C=require('offline/MissionCatalog')
 local vip=card_vip_desc[O.state.role.vipLevel]
 for id in pairs(card_elite_loot_card_mission)do
  local d=card_pworld_desc[id]
  if C.stars(O.state,id)==3 and O.state.role.level>=d.OpenLevel and #H.pool(id)>0 then
   local remaining=S.remaining(O,id);local n=math.min(10,vip.SweepLimit,remaining<0 and 10 or remaining)
   if n>0 then list[#list+1]={missionID=id,leftTime=n,costAp=require('offline/Stamina').cost(id)}end
  end
 end
 table.sort(list,function(a,b)return a.missionID>b.missionID end)
 return{list=list}
end
function H.chapterMission()
 if not(PWorldLogic and MissionLogic and MissionLogic.GetMissionIdList)then return 0 end
 local param=PWorldLogic:GetParam();if not param then return 0 end
 local chosen=0
 for _,id in ipairs(MissionLogic:GetMissionIdList(param.pworldtype,param.pworldid)or{})do
  if #H.pool(id)>0 then
   if id==H.selected()then return id end
   if chosen==0 or id<chosen then chosen=id end
  end
 end
 return chosen
end
function H.selected()
 return (AutoFightUI and AutoFightUI.layer and AutoFightUI.missionInfo and AutoFightUI.missionInfo.missionId)
  or(MissionLogic and MissionLogic.SelectedMissionID)or 0
end
function H.due(O,id,n)return #H.pool(id)>0 and H.count(O,id)+(n or 1)>=H.limit end
return H
