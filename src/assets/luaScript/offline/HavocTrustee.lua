-- Scene-local 天宫托管。每个节点只提交一个原有请求；战斗、宝箱均由原协议结算。
local H={}
local active,pending,epoch=false,nil,0
local function stop(why)
 epoch=epoch+1;active=false;pending=nil
 if Fightsystem then
  Fightsystem.bTrusteeshipFight=false
  if Fightsystem.updateTrusteeshipButton then Fightsystem.updateTrusteeshipButton()end
 end
 if why and messagebox then messagebox:create1('托管',why)end
end
function H.active()return active end
function H.prepare(F)
 if active then F.bTrusteeshipFight=true;F.bAutoFight=true end
end
function H.toggle(F)
 if not F.bTrusteeshipFight then stop();return end
 active=true;pending='battle';epoch=epoch+1
end
local function later(fn,delay)
 local e=epoch
 SchedulerCom:scheduleScriptFunc(function()
  if active and epoch==e then
   local ok,err=pcall(fn)
   if not ok then stop(tostring(err))end
  end
 end,delay or 0,false)
end
function H.result(F)
 if not active or not F.pvpMsgResult or F.pvpMsgResult.type~=card_cs_pb.PK_HAVOC then return end
 pending=nil
 if F.pvpMsgResult.winnerCamp~=card_cs_pb.CAMP_SELF then stop('本次战败，托管已停止');return end
 -- 结算页完成原有进场动画后再前进，避免切场景时引用未就绪节点。
 later(function()SkyFightCalc.hideUI()end,2)
end
function H.mapReady()
 if not active or pending then return end
 later(function()
  if pending or not SkyMap or not SkyMap.lyrMap or not SkyLogic.S2CHavocInfo then return end
  local info=SkyLogic.S2CHavocInfo
  if info.cur_map_id~=SkyMap.iMapID or info.cur_node_id~=SkyMap.iTargetID then
   stop('节点已变化，托管已停止');return
  end
  local node=info.cur_node_id
  if node>SkyMap.walknum then stop('本张天宫地图已通关');return end
  if node%2==0 then
   pending='award'
   if SkyLogic:getAward()==false then stop('宝箱暂时无法领取，托管已停止')end
  else
   if Offline.state.role.ap<card_cs_pb.HAVOC_COST_AP then stop('体力不足，托管已停止');return end
   pending='match'
   if SkyLogic:getMatchTeam()==false then stop('无法获取下一节点对手，托管已停止')end
  end
 end)
end
function H.award(award)
 if not active or pending~='award' then return false end
 pending=nil
 SkyLogic:onGetInfo(award.info,true)
 -- 原请求已经发奖，重建地图以显示下一节点；托管不弹出逐件领奖动画。
 SkyMap:enterCurrMapUI()
 return true
end
function H.match(team)
 if not active or pending~='match' then return false end
 pending=nil
 SkyTeamLogic:onGetMatchTeam(team)
 if SkyTeamLogic:getLeftDeadTimes()<=0 then stop('可用上阵人数不足，托管已停止');return true end
 if Offline.state.role.ap<team.apcost then stop('体力不足，托管已停止');return true end
 local array=FightArrayMgr:GetArray(TeamArrayType.SKY_ATK)
 if not array or not array.leaderInstID or not Offline.find(array.leaderInstID) then
  stop('天宫队伍没有队长，托管已停止');return true
 end
 pending='battle'
 later(function()
  -- 走原阵容页的出战链路，保留进场动画和 OnFightResult 所需的卡牌层。
  FightArrayLayer:ShowFightArrayLayer(TeamArrayType.SKY_ATK)
  if not FightArrayLogic or FightArrayLogic:Fighting()==false or not FightArrayLogic.bClickFight then
   stop('下一节点出战失败，托管已停止')
  end
 end)
 return true
end
function H.failure()if active then stop('节点请求失败，托管已停止')end end
return H
