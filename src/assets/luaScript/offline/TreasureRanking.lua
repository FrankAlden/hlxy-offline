-- Local comparison board; every opponent is explicitly a simulated player.
local R={};local names={'清风','明月','松间客','听雨','流云','归鸿','星河','望舒','青岚','墨竹','南山','云舟','晚晴','长歌','白露','雪见','竹影','疏桐','知秋','浮生'}
function R.build(O,points,noCache)
 local g=O.state.role.gid;local rows={}
 for i,name in ipairs(names)do rows[#rows+1]={gid={high=900095,low=i},points=(#names-i+1)*25,name=name,bot=true}end
 rows[#rows+1]={gid={high=g.high,low=g.low},points=points,name=O.state.role.name or'我',bot=false}
 table.sort(rows,function(a,b)if a.points~=b.points then return a.points>b.points end;if a.bot~=b.bot then return not a.bot end;return a.gid.low<b.gid.low end)
 local rank,list=0,{}
 if PlayerInfo and not noCache then PlayerInfo.playerInfos=PlayerInfo.playerInfos or{};PlayerInfo.playerCacheTimes=PlayerInfo.playerCacheTimes or{}end
 for i,row in ipairs(rows)do
  if not row.bot then rank=i end
  list[i]={gid=row.gid,points=row.points}
  if PlayerInfo and not noCache then
   local key=row.gid.high..'-'..row.gid.low
   local player=PlayerInfo.playerInfos[key]or{gid=row.gid,openid='',guild={name=''},pvp={rank=0,groupRank=0,atkwin=0,defwin=0},clusterPvp={},world=1,team={},buff={buffs={}}}
   player.name=row.name;player.level=row.bot and 70 or O.state.role.level;player.vipLevel=row.bot and 0 or O.state.role.vipLevel;player.bp=player.bp or 0
   PlayerInfo.playerInfos[key]=player;PlayerInfo.playerCacheTimes[key]=(GetServerTime and GetServerTime())or require('offline/Tasks').now(O)
  end
 end
 return {listItem=list,myRank=rank,myPoints=points}
end
return R
