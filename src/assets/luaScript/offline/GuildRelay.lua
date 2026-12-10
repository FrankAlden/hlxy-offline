-- Guild relay: casualties persist, surviving cards start each subsequent bout at full HP.
local G={};local A=require('offline/LocalArena');local B=require('offline/BattlePower');local T=require('offline/Tasks')
local function copy(t)return T.clone(t)end
function G.teams(O,v)
 local teams=copy(v.guildTeams or {})
 if not teams[1] then teams[1]=copy(v.team or {members=O.state.team,leader=O.state.leader})end
 return teams
end
function G.limit(target)return target==9 and 5 or 3 end
function G.validate(O,teams,limit,validateTeam)
 local seen={};local count=0
 for i=1,limit do local t=teams[i]
  if t and t.members and #t.members>0 then
   validateTeam(O,t);count=count+1
   for _,m in ipairs(t.members)do assert(not seen[m.instID],'同一张卡牌不能加入多支帮战队伍');seen[m.instID]=true end
  end
 end
 assert(count>0,'请至少设置一支帮战队伍')
end
function G.prepare(O,v,target,serial)
 local teams=copy(v.guildSurvivors or G.teams(O,v));local alive=false
 for i=1,G.limit(target)do if teams[i]and #teams[i].members>0 then alive=true end end
 assert(alive,'本轮帮战队伍已全部战败，请退出战场调整阵容或开始新战局')
 local cards,enemyTeams,used={},{},{}
 for i=1,G.limit(target)do
  local lineup=A.botLineup(O,(target*3+i*7-2)%30+1,serial+i,used)
  for _,c in ipairs(lineup.cards)do cards[#cards+1]=c;used[c.resID%1000]=true end
  enemyTeams[i]={members=lineup.members,leader=lineup.leader}
 end
 return {teams=teams,enemyTeams=enemyTeams,enemyCards=cards,target=target}
end
local function survivors(team,array)
 local hp={};for _,v in ipairs(array)do hp[v.arrayPos]=v.lefthp end
 local result={members={}}
 for _,m in ipairs(team.members)do if (hp[m.arrayPos]or 0)>0 then result.members[#result.members+1]=copy(m)end end
 if #result.members>0 then
  result.leader=team.leader;local found=false;for _,m in ipairs(result.members)do if m.instID==result.leader then found=true end end
  if not found then result.leader=result.members[1].instID end
 else result.leader=0 end
 return result
end
function G.fight(O,pending,ticket)
 local source=require('offline/MaxBot').state(O);local state={};for k,v in pairs(source)do state[k]=v end
 state.cards=copy(pending.enemyCards);local enemy={state=state}
 function enemy.find(id)for _,c in ipairs(state.cards)do if c.instID==id then return c end end end
 local teams,foes=copy(pending.teams),copy(pending.enemyTeams);local i,j=1,1;local matches={};local limit=G.limit(pending.target)
 local function nextTeam(list,n)while n<=limit and (not list[n] or #list[n].members==0)do n=n+1 end;return n end
 while true do
  i=nextTeam(teams,i);j=nextTeam(foes,j);if i>limit or j>limit then break end
  local op=A.teamOpponent(enemy,foes[j],ticket+#matches+1)
  op.firstCamp=B.calculate(O.state,teams[i].members,teams[i].leader)>=B.calculate(state,foes[j].members,foes[j].leader)and 0 or 1
  local battle,won=A.battle(O,op,ticket+#matches+1,teams[i]);battle.relaySelfTeam=i;battle.relayEnemyTeam=j
  matches[#matches+1]=battle
  if won then
   teams[i]=survivors(teams[i],battle.array.selfArray);foes[j]={members={},leader=0};j=j+1
  else
   foes[j]=survivors(foes[j],battle.array.enemyArray);teams[i]={members={},leader=0};i=i+1
  end
  assert(#matches<=limit*2,'帮战接力次数异常')
 end
 return matches[1],j>limit and i<=limit,matches,teams
end
return G
