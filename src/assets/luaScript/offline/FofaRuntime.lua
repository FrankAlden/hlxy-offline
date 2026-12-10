-- v72: original Fofa event ownership. Only new challenges opt in; completed
-- replies and older live challenges retain their original rules and RNG.
local V={version=1}
function V.open(ctx)
 local v=ctx.saved and ctx.saved.fofaRuntimeVersion
 assert(v==nil or v==V.version,'佛法战斗规则版本无效')
 ctx.fofaCurrent=v==V.version
end
function V.enabled(ctx)return ctx and ctx.fofaCurrent==true end
-- Frozen configuration only. No account data, mutable HP or conditions cached.
local runes={}
function V.runeFamily(name)
 if runes[name]then return runes[name]end
 local out={};local roots={};local child={}
 for id,d in pairs(rune_desc)do if d.NextID and d.NextID>0 then child[d.NextID]=true end end
 for id,d in pairs(rune_desc)do if d.Name==name and not child[id]then roots[#roots+1]=id end end
 assert(#roots==1,'佛法指定符文系列不唯一：'..name)
 local id=roots[1]
 while id and id>0 do
  assert(not out[id]and rune_desc[id],'佛法指定符文链路无效')
  out[id]=true;id=rune_desc[id].NextID
 end
 runes[name]=out;return out
end
return V
