-- Ally-target eligibility, frozen per encounter. No RNG, config scan or cache.
local H={version=1}
function H.mark(saved)
 local v=saved.allyTargetVersion
 assert(v==nil or v==H.version,'Unknown ally-target rule')
 if saved.round==nil or saved.round==0 then saved.allyTargetVersion=H.version end
 return saved
end
function H.open(ctx)
 local v=ctx.saved and ctx.saved.allyTargetVersion
 assert(v==nil or v==H.version,'Unknown ally-target rule')
 ctx.allyTargetPolicy=v==H.version
end
function H.enabled(ctx)return ctx and ctx.allyTargetPolicy==true end
local function hidden(u)return u and u.hp>0 and u.fx and u.fx.statuses and u.fx.statuses.hidden~=nil end
function H.blocked(ctx,source,target)
 return H.enabled(ctx)and source~=nil and source~=target and source.camp==target.camp and hidden(target)or false
end
function H.pool(ctx,source,team)
 if not H.enabled(ctx)then return team end
 local out
 for i,u in ipairs(team)do
  if H.blocked(ctx,source,u)then
   if not out then out={};for j=1,i-1 do out[#out+1]=team[j]end end
  elseif out then out[#out+1]=u end
 end
 return out or team
end
-- HOTs retain the original producer key even when the producer has died.
-- A source's disappearance must not turn an ally HOT into self-healing.
function H.statusBlocked(ctx,target,status)
 if not H.enabled(ctx)or not hidden(target)then return false end
 local source=status and status.sourceKey
 if type(source)~='string'then return false end
 local own=target.camp==0 and ('i:'..target.instID)or ('e:'..ctx.stage..':'..target.pos)
 return source~=own and source:sub(1,2)==own:sub(1,2)
end
return H
