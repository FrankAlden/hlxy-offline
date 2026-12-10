-- Client projection only. Never writes account progress, cards or resources.
-- Config index: one generation. Ownership: per instance across bag AND store.
-- Hooks mark IDs; the next frame reads the accepted client models after the
-- complete synchronous reply batch. A move therefore never becomes a lost card.
local M={metrics={builds=0,scans=0,examined=0,sorts=0,entries=0,notifications=0}}
local index,refs,account,bag,store,progress,ready
local members,instances,entries,order={},{},{},{}
local cards,characters={},{}
local pendingCount=0
local listeners={}
local scheduleID,scheduler
local legacyDirty=true
local errors,errorOrder={},{}
local function diagnostic(id,field,why)
  local key=tostring(id)..':'..field
  if not errors[key]then
    if #errorOrder==128 then errors[table.remove(errorOrder,1)]=nil end
    errorOrder[#errorOrder+1]=key
  end
  errors[key]='佛法角色 '..tostring(id)..' / '..field..'：'..tostring(why)
  return errors[key]
end
M.diagnostic=diagnostic
function M.diagnostics()local r={};for _,k in ipairs(errorOrder)do r[#r+1]=errors[k]end;return r end
local function cancel()
  if scheduleID then scheduler:unscheduleScriptEntry(scheduleID);scheduleID=nil;scheduler=nil end
end
function M.invalidateAccount()
  cancel();ready=false;legacyDirty=true;members={};instances={};entries={};order={};cards={};characters={};pendingCount=0
end
function M.invalidateConfig()
  index=nil;refs=nil;errors={};errorOrder={};M.invalidateAccount()
end
local function static()
  if refs and (refs[1]~=fofa_desc or refs[2]~=card_hero_desc or refs[3]~=card_collections_desc
    or refs[4]~=card_scoredesc or refs[5]~=fofa_level_desc)then M.invalidateConfig()end
  if index then return index end
  assert(fofa_desc and card_hero_desc and card_collections_desc and card_scoredesc and fofa_level_desc,'佛法原配置未加载')
  refs={fofa_desc,card_hero_desc,card_collections_desc,card_scoredesc,fofa_level_desc}
  local x={ids={},byID={},byRes={},books={}}
  for id,d in pairs(fofa_desc)do
    local e={id=id,desc=d,needs={}}
    local collection=CommonFunc:getCardCollectionConfig(id,1)
    e.name=collection and collection.Name or ''
    e.worst=CommonFunc:getWorstCardCfgByCharacter(id)
    if not collection then e.error=diagnostic(id,'card_collections_desc','缺少角色图鉴')end
    if not e.worst then e.error=diagnostic(id,'card_hero_desc','缺少原代表形态')end
    for lv=0,MAX_FOFA_LEVEL do
      local book=d.Book and d.Book[math.min(4,math.floor(lv/4)+1)]
      local nextLevel=fofa_level_desc[lv+1]
      local num=lv==MAX_FOFA_LEVEL and 0 or (nextLevel and nextLevel.ConsumeNum and nextLevel.ConsumeNum[d.ConsumeType])
      if not book or not card_scoredesc[book] or not FofaLogic:isFofaBook(book)
        or type(num)~='number' or num<0 or num~=math.floor(num) then
        e.error=diagnostic(id,'Book/ConsumeNum level '..lv,'经书或需求配置缺失')
      else
        e.needs[lv]={book,num};x.books[book]=x.books[book]or{};x.books[book][id]=true
      end
    end
    x.ids[#x.ids+1]=id;x.byID[id]=e
  end
  table.sort(x.ids)
  for resid,h in pairs(card_hero_desc)do if CommonFunc:IsMainCard(resid)then
    local id=CommonFunc:GetCollectionID(resid)
    if x.byID[id]then x.byRes[resid]=id end
  end end
  index=x;M.metrics.builds=M.metrics.builds+1;return x
end
function M.need(id,lv)
  local e=static().byID[id]
  if not e then return 0,0,diagnostic(id,'fofa_desc','没有佛法配置')end
  local n=e.needs[lv]
  if e.error or not n then return 0,0,e.error or diagnostic(id,'level',lv)end
  return n[1],n[2]
end
function M.validRes(resid)
  local id=static().byRes[resid];local e=id and index.byID[id]
  if not e then return nil,diagnostic(resid,'fofa_desc','此形态没有对应佛法配置')end
  if e.error then return nil,e.error end
  return id
end
local function wake()
  if scheduleID or not next(listeners)then return end
  scheduler=CCDirector:sharedDirector():getScheduler()
  scheduleID=scheduler:scheduleScriptFunc(function()cancel();M.flush()end,0,false)
end
function M.cardChanged(id)
  if not ready or not id or id<=0 then return end
  if not cards[id]then cards[id]=true;pendingCount=pendingCount+1 end
  -- Closing a page cannot accumulate an unbounded history of removed IDs.
  if pendingCount>512 then M.invalidateAccount()end
  wake()
end
function M.characterChanged(id)
  if ready and index.byID[id]then characters[id]=true;wake()end
end
function M.bookChanged(id)
  if ready then for char in pairs(index.books[id]or{})do characters[char]=true end
    if next(characters)then wake()end
  end
end
local function add(id,resid)
  local char=index.byRes[resid]
  if char then members[char]=members[char]or{};members[char][id]=resid;instances[id]=char end
end
local function owned(id)
  local best,inst
  for i,res in pairs(members[id]or{})do
    -- Original rule: highest numeric resID. Same-form ties use stable instID;
    -- only representative identity changes, never ownership or cultivation.
    if not best or res>best or(res==best and i<inst)then best,inst=res,i end
  end
  return best,inst
end
local function entry(id)
  local s=index.byID[id];local res,inst=owned(id)
  local level,partial=FofaLogic:getCharacterDetail(id)
  local invalid=type(level)~='number' or level~=math.floor(level) or level<0 or level>MAX_FOFA_LEVEL
    or type(partial)~='number' or partial~=math.floor(partial) or partial<0 or partial==math.huge
  if invalid then
    M.metrics.entries=M.metrics.entries+1
    return {id=id,resID=res or s.worst,instID=inst,owned=res~=nil,name=s.name,
      error=diagnostic(id,'progress','修炼记录格式无效')}
  end
  local book,need,why=M.need(id,level)
  local have=book~=0 and CardScore:GetScoreValueByID(book)or 0
  local open=FofaLogic:isFofaOpen(id)
  M.metrics.entries=M.metrics.entries+1
  return {id=id,resID=res or s.worst,instID=inst,owned=res~=nil,name=s.name,level=level,partial=partial,
    book=book,need=need,have=have,open=open,sealed=s.desc.IsSeal==1,error=why or s.error,
    red=open and level<MAX_FOFA_LEVEL and need>0 and partial+have>=need}
end
local function same(a,b)
  if not a then return false end
  for k,v in pairs(a)do if b[k]~=v then return false end end
  for k,v in pairs(b)do if a[k]~=v then return false end end
  return true
end
local function sort()
  order={};for _,id in ipairs(index.ids)do if entries[id].owned then order[#order+1]=id end end
  for _,id in ipairs(index.ids)do if not entries[id].owned then order[#order+1]=id end end
  M.metrics.sorts=M.metrics.sorts+1
end
function M.flush()
  cancel();static()
  local currentAccount=CardRole and CardRole.roleData
  local currentBag=CardLogic and CardLogic.cardlist or{}
  local currentStore=storelogic and storelogic.cardlist or{}
  if account~=currentAccount or bag~=currentBag or store~=currentStore or progress~=FofaLogic.characterFofaList then
    M.invalidateAccount()
  end
  local changed,reordered={},false
  if not ready then
    account=currentAccount;bag=currentBag;store=currentStore;progress=FofaLogic.characterFofaList
    for _,list in ipairs({bag,store})do for id,c in pairs(list)do
      add(id,c.m_iResID);M.metrics.examined=M.metrics.examined+1
    end end
    M.metrics.scans=M.metrics.scans+1
    for _,id in ipairs(index.ids)do entries[id]=entry(id);changed[id]=true end
    sort();ready=true;reordered=true
  else
    for inst in pairs(cards)do
      local old=instances[inst]
      if old then members[old][inst]=nil;instances[inst]=nil;characters[old]=true end
      local c=bag[inst]or store[inst]
      if c then add(inst,c.m_iResID);local id=instances[inst];if id then characters[id]=true end end
    end
    for id in pairs(characters)do
      local e=entry(id);local previous=entries[id]
      if not same(previous,e)then
        if previous.owned~=e.owned then reordered=true end
        entries[id]=e;changed[id]=true
      end
    end
    if reordered then sort()end
  end
  cards={};characters={};pendingCount=0
  if next(changed)then
    legacyDirty=true
    M.metrics.notifications=M.metrics.notifications+1
    for _,fn in pairs(listeners)do fn(changed,reordered)end
  end
  return order,entries
end
-- View reads do not flush inside each row: open/batch boundary does it once.
function M.at(position)local id=order[position];return id and entries[id]end
function M.get(id)return entries[id]end
function M.size()return #order end
function M.subscribe(owner,fn)listeners[owner]=fn end
function M.unsubscribe(owner)listeners[owner]=nil;if not next(listeners)then cancel()end end
function M.listenerCount()local n=0;for _ in pairs(listeners)do n=n+1 end;return n end
function M.syncLegacy()
  M.flush();local f=FofaLogic
  if not legacyDirty then return end
  f.cardCollections={};f.hashCardCollections={};f.ownCharacters={};f.hashOwnCharacters={};f.noOwnCharacters={};f.hashNoOwnCharacters={}
  for _,id in ipairs(index.ids)do f.cardCollections[#f.cardCollections+1]=id;f.hashCardCollections[id]=true end
  for _,id in ipairs(order)do local e=entries[id]
    if e.owned then f.ownCharacters[#f.ownCharacters+1]=id;f.hashOwnCharacters[id]={iResID=e.resID,iInstID=e.instID}
    else f.noOwnCharacters[#f.noOwnCharacters+1]=id;f.hashNoOwnCharacters[id]=true end
  end
  legacyDirty=false
end
return M
