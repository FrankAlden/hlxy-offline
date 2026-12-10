-- Only coalesce display work within the already-committed O.flush batch.
-- No new scheduler/listener, no gameplay mutation, and no cross-frame retention.
local C={};local depth=0;local pending,order={},{}
function C.begin()depth=depth+1 end
function C.defer(key,fn)
 if depth==0 then return fn()end
 if not pending[key]then order[#order+1]=key end;pending[key]=fn
end
function C.finish()
 depth=depth-1;if depth>0 then return{}end
 assert(depth==0,'符文展示批次嵌套错误')
 local work,keys=pending,order;pending={};order={};local errors={}
 for _,k in ipairs(keys)do local ok,e=pcall(work[k]);if not ok then errors[#errors+1]=tostring(e)end end
 return errors
end
function C.pending()return #order end
-- A notification can concern another character or a slot shifted by unwear.
-- Match the open detail by stable character and instance, never the old index.
function C.characterInstance(panel,character)
 if not panel or not panel.layer or not panel.S2CRuneInst or not character then return nil end
 if character.characterID~=CommonFunc:GetCollectionID(panel.targetCharacterID)then return nil end
 local id=panel.S2CRuneInst.instID
 for i,v in ipairs(character.list or {})do if v.instID==id then return v,i end end
 if character.spec and character.spec.instID==id then return character.spec,RuneGroupSlotNum end
 return nil
end
return C
