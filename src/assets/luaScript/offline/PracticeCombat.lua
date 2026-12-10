-- Approved temporary Val/100 conversion (2026-09-10), NOT official server math.
-- Account PRACTICE never reads or modifies FOFA/TRUMP training.
local P={version=1};local C=require('offline/PracticeConfig')
local keys={'physicalDamagePct','physicalResistPct','magicDamagePct','magicResistPct',
 'hitPct','dodgePct','critPct','tenacityPct'}
local function uint(n)return type(n)=='number'and n%1==0 and n>=0 and n<=4294967295 end
function P.snapshot(s,c)
 local levels=C.levels(s);local values={}
 for i,n in ipairs(levels)do values[i]=C.row(i,n).Val end
 return {version=P.version,divisor=100,instID=c.instID,resID=c.resID,levels=levels,values=values}
end
function P.validate(v,c)
 assert(type(v)=='table'and v.version==1 and v.divisor==100,'神通战斗快照规则无法确认')
 assert(v.instID==c.instID and v.resID==c.resID and uint(v.instID)and v.instID>0,'神通快照角色身份不一致')
 assert(type(v.levels)=='table'and type(v.values)=='table','神通快照缺少等级或效果')
 for i=1,#keys do assert(v.values[i]==C.row(i,v.levels[i]).Val,'神通快照数值与原配置不一致')end
 for k in pairs(v.levels)do assert(uint(k)and k>=1 and k<=#keys,'神通快照包含未知等级项')end
 for k in pairs(v.values)do assert(uint(k)and k>=1 and k<=#keys,'神通快照包含未知效果项')end
end
function P.open(ctx)
 local marker=ctx.saved and ctx.saved.practiceVersion
 assert(marker==nil or marker==P.version,'神通战斗规则版本无效')
 local bound,active={},false
 local units={};for _,u in ipairs(ctx.allies)do units[#units+1]=u end
 if ctx.options and ctx.options.pvp then for _,u in ipairs(ctx.enemies)do if u.practiceSnapshot then units[#units+1]=u end end end
 for _,u in ipairs(units)do
  local v=u.practiceSnapshot
  if marker then
   P.validate(v,{instID=u.instID,resID=u.resid})
   local stats={}
   for i,k in ipairs(keys)do if v.values[i]~=0 then stats[k]=v.values[i]/v.divisor;active=true end end
   bound[u]=stats
  else assert(v==nil,'旧挑战不能中途追加神通')end
 end
 -- Private encounter-owned scalars detached after full boundary validation.
 -- Source mutations cannot change a running hit. Next open validates again.
 ctx.practiceStats=bound;return active
end
function P.add(ctx,u,out)
 local stats=ctx.practiceStats and ctx.practiceStats[u];if not stats then return end
 for k,v in pairs(stats)do out[k]=(out[k]or 0)+v end
end
return P
