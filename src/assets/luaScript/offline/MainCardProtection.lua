-- Only explicitly protected preset/granted instances are locked by default.
-- Subsequent activity drops are ordinary unlocked cards; manual locks persist.
local P={version=2}
function P.main(s,id)
 for _,where in ipairs({'cards','warehouse'})do for _,c in ipairs(s and s[where]or{})do
  if c.instID==id then local h=card_hero_desc[c.resID];return h and h.Type==1 or false end
 end end
 return false
end
function P.locked(s,id)
 local v=s and s.cardProtection and s.cardProtection[tostring(id)]
 if v~=nil then return v==true end
 return false
end
function P.set(s,id,value)
 s.cardProtection=s.cardProtection or{};s.cardProtection[tostring(id)]=value==true
end
function P.migrate(s)
 if s.cardProtectionVersion==P.version then return false end
 -- v1 already marked initial cards explicitly. Keep those marks and manual
 -- overrides; do not infer provenance from a later drop's hero type or level.
 s.cardProtection=s.cardProtection or{}
 s.cardProtectionVersion=P.version;return true
end
return P
