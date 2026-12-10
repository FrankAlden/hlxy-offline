-- Offline implementation of protocol 58 (CS_CMD_CARD.OTHER_TEAM), minimal form (A-1).
-- 入口在 offline/Offline.lua：if cmd==p.OTHER_TEAM then require('offline/OtherTeam').execute(O,req)
-- 世界 Boss 布阵页点「出战」时客户端必发 SET_OTHER_TEAM（fight/FightSysBase.lua:599
-- -> fightarray_data.lua:175-176 -> fightarray_mgr.lua:55-75），离线层原来没有 OTHER_TEAM
-- 分支，于是落到 Offline.lua:697 的兜底 error() 变成弹框。这里给最小实现：
--   * SET/DEL：回最小 ack（客户端 fire-and-forget，不读回包）；**不落库**（A-1 不含持久化，
--     所以世界 Boss 的阵型依旧不会保存/复原，观感与修复前一致，只是不再弹框）。
--   * GET：回声 id，并按协议把阵容原样回给客户端（离线没有服务端副本，回声即最接近语义）。
--   * PK_TEAM_GET：**必须回包**。challenge_array.lua:49-56 reqQueryArray 要等到
--     rspQueryArray 才 ChallengeUI.showUI()，不回包就是「把弹框换成卡死」。
--   * PK_TEAM_SET：回 ack（客户端只清 iQueryReason）。
--   * 未知子命令 / 任何异常：只 O.log，**绝不 error**（离线测试版不能再弹框）。
-- 不新增/不修改任何协议字段：OTHER_TEAM/CSOtherTeam/S2COtherTeam/CardTeam/CSPKTeamList
-- 全部已存在于 cs/card_cs_pb.lua。无 state、无缓存、无定时器。
local M={}
function M.execute(O,req)
 local p=card_cs_pb
 local q=req.msg2s.otherTeam
 local cmd=q.cmd
 if cmd==p.SET_OTHER_TEAM then
  -- 玩家刚在布阵页按下出战。离线不保存阵型（A-1），只按协议回一条最小 ack。
  local id=q.otherTeam and q.otherTeam.id or 0
  O.emit(O.response(p.OTHER_TEAM,'otherTeam',{cmd=p.SET_OTHER_TEAM,otherTeam={id=id}}));return
 end
 if cmd==p.DEL_OTHER_TEAM then
  O.emit(O.response(p.OTHER_TEAM,'otherTeam',{cmd=p.DEL_OTHER_TEAM,otherTeam={id=q.id or 0}}));return
 end
 if cmd==p.GET_OTHER_TEAM then
  -- 回声：离线没有服务端副本可读，把请求里的 id 原样回给客户端（不伪造阵容内容）。
  O.emit(O.response(p.OTHER_TEAM,'otherTeam',{cmd=p.GET_OTHER_TEAM,otherTeam={id=q.id or 0}}));return
 end
 if cmd==p.PK_TEAM_GET then
  -- 挑战/帮派战/阵营战在等这个回包；离线没有对手的多套阵容，回空列表但**必须回**。
  local list={}
  local sent=q.pkTeamList
  if type(sent)=='table'and type(sent.arrayList)=='table'and #sent.arrayList>0 then
   for i=1,#sent.arrayList do list[#list+1]={line=sent.arrayList[i].line or i,team=sent.arrayList[i].team}end
  end
  O.emit(O.response(p.OTHER_TEAM,'otherTeam',{cmd=p.PK_TEAM_GET,pkTeamType=q.pkTeamType or 0,pkTeamList={arrayList=list}}));return
 end
 if cmd==p.PK_TEAM_SET then
  O.emit(O.response(p.OTHER_TEAM,'otherTeam',{cmd=p.PK_TEAM_SET,pkTeamType=q.pkTeamType or 0}));return
 end
 -- 兜底：新子命令不认识就只记日志，绝不 error（离线测试版不支持弹框）。
 O.log('otherTeam cmd '..tostring(cmd))
end
return M

