-- Compile only this encounter's original skill evidence at the trust boundary.
-- Detached entries live on ctx and are discarded with it. No per-hit table scan
-- or evidence copy, and no dependency on an unrelated cultivated teammate.
local S={}
local known
local passiveRules={
 [11200200]={percent='nirvanaNormalHealingPercent'},
 [11200201]={percent='nirvanaAdvancedHealingPercent'},
}
function S.bind(ctx)
  local evidence=require('offline/TrumpSkillEvidence');local index={};local needed=false
 if not known then known={};for _,id in ipairs(evidence.ids())do known[id]=true end end
 for _,group in ipairs({ctx.allies,ctx.enemies})do for _,u in ipairs(group)do
  for _,id in ipairs({u.skill,u.ulti})do if id and not index[id]then
   local row=evidence.evidence(id)
   assert(not known[id]or row.verified,'原技能证据配置不一致：'..tostring(id))
   index[id]=row
   if row.verified then for _,e in ipairs(row.effects)do
    if e.kind=='applyStatus'or e.kind=='damageCondition'or e.kind=='leech'or(passiveRules[id]and e.kind=='selfRevive')then needed=true end
   end end
  end end
 end end
 ctx.skillTriggers=index;return needed
end
function S.effects(ctx,id)
 local row=ctx.skillTriggers and ctx.skillTriggers[id]
 return row and row.verified and row.effects or {}
end
function S.passive(ctx,id)
 local rule=passiveRules[id];if not rule then return nil end
 for _,e in ipairs(S.effects(ctx,id))do
  if e.kind=='selfRevive'and e.trigger=='onDeath'and e.params.timing=='immediate'and e.params.maxUses==1
   and e.params.bypassBleedSeal==true then return rule end
 end
end
function S.pierces(ctx,id,name)
 for _,e in ipairs(S.effects(ctx,id))do if e.kind=='pierceUndying'then
  for _,n in ipairs(e.statuses or e.params and e.params.statuses or {})do if n==name then return true end end
 end end;return false
end
return S
