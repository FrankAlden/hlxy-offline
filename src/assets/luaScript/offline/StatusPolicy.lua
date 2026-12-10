-- User confirmed 2026-09-10: Shaseng's own six-round Fofa revival is exclusive.
-- Do not combine another Douzhan's stats/expiry/persistence or queue a catch-up.
local P={version=1,exclusiveDouzhanCharacter=303}
function P.exclusiveRevive(u,e)
 return u.fofaEffects and u.fofaEffects.characterID==P.exclusiveDouzhanCharacter
  and e.kind=='selfRevive'and e.status=='douzhan'
end
function P.blocked(old,name,options)
 return name=='douzhan'and old and old.options.exclusiveDouzhan==P.version
end
function P.same(old,new)
 return require('offline/TrumpProfiles').equal(old,new)
end
function P.validate(u,name,b)
 if not b.options or b.options.exclusiveDouzhan==nil then return end
 assert(name=='douzhan'and b.options.exclusiveDouzhan==P.version
  and b.sourceKey=='i:'..tostring(u.instID),'斗战互斥快照来源无效')
 local found=false
 for _,e in ipairs(require('offline/FofaProfiles').effects(u,'selfRevive'))do
  if P.exclusiveRevive(u,e)and P.same(b.stats,e.stats)
   and b.options.keepDeath==e.keepDeath and b.dispellable==(e.dispellable~=false)
   and u.fx.uses['fofaRevive:'..e.stage]==1 then found=true end
 end
 assert(found,'斗战互斥快照与原佛法不一致')
end
return P
