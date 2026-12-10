-- Intrinsic Zhenyuan rules, frozen at the new-battle boundary.
-- No account reads, global caches, random draws or protocol extensions.
local Z={version=1}
local P=require('offline/FofaProfiles')
function Z.mark(saved)
 local v=saved.zhenyuanVersion
 assert(v==nil or v==Z.version,'不支持此镇元子战斗规则版本')
 if saved.round==nil or saved.round==0 then saved.zhenyuanVersion=Z.version end
 return saved
end
function Z.bind(ctx)
 local v=ctx.saved and ctx.saved.zhenyuanVersion
 assert(v==nil or v==Z.version,'不支持此镇元子战斗规则版本')
 if v~=Z.version then return false end
 local units,active={},false
 for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
  local h=card_hero_desc[u.resid]
  -- NPCs sharing the skill ID retain their own encounter rules.
  if u.resid%1000==311 and h and h.Type==1
    and not(ctx.options.guildMission and u.camp==1)then
   units[u]=true;active=true
  end
 end end
 if active then ctx.zhenyuan=units end
 return active
end
function Z.dispellable(ctx,u,e)
 return not(ctx.zhenyuan and ctx.zhenyuan[u]and e.source.trumpID==3110
  and e.params.status=='immortal')
end
function Z.appended(ctx,u,target,id,actionHp,actionMaxhp,miss)
 if not ctx.zhenyuan or not ctx.zhenyuan[u]or id~=11100235
   or miss or P.one(target,'immuneAppended')then return 0 end
 -- Snapshot once at cast start. No attack, crit, element or PvP multiplier.
 return math.floor(math.max(0,actionMaxhp-actionHp)*7/4)
end
function Z.damage(ctx,u,target,id,amount,miss)
 if not ctx.zhenyuan or not ctx.zhenyuan[u]or miss
   or(id~=11200320 and id~=11200321)then return amount end
 -- One multiplier at impact, before shared mitigation/life protection.
 -- Multiple debuffs never stack this bonus; positive/expired buffs do not count.
 for _,b in pairs(target.fx and target.fx.statuses or {})do
  if b.negative and b.expires>=ctx.saved.round then return math.floor(amount*3/2)end
 end
 return amount
end
return Z
