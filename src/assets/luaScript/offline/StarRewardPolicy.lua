-- Restore only original evidenced resources; never substitute a different item.
local P={id='v26-original-icon-config-and-explicit-quantity',
  legacyID='v25-display-currency-or-three-purple-peaches'}
local Icons=require('offline/AwardIcon')
-- Offline supplements for the eight absent server loot rows. The original
-- chapter screen shows a single item/card icon and no quantity. Grant one
-- matching item per claim; actual loot tables and explicit counts take priority.
local singleIconLoot={
 [31900101]=61135000,[31900102]=61144000,
 [31900131]=21300302,[31900132]=21300110,[31900133]=21300303,
 [31900134]=24300400,[31900135]=24400401,[31900136]=21400120
}
function P.amount(display)
  if type(display)~='string'then return nil end
  local text=display:match('^%s*(.-)%s*$');local n
  if text:match('^%d+$')then n=tonumber(text)
  else local value=text:match('^(%d+)万$')or text:match('^(%d+%.%d+)万$');if value then n=tonumber(value)*10000 end end
  if n and n>0 and n%1==0 and n<=2147483647 then return n end
end
function P.describe(icon)
  require('restable/card_scoredesc');require('restable/card_hero_desc')
  local item=Icons.resolve(icon);local kind,id=item.Type,item.ResID
  local out={icon=icon,id=id,itemType=kind}
  if kind==ItemType.TB or kind==ItemType.BY or kind==ItemType.AP then
    out.kind=kind==ItemType.TB and 'tb' or kind==ItemType.BY and 'by' or 'ap';out.name=ItemConfig[kind].Name
  elseif kind==ItemType.SCORE then
    local d=assert(card_scoredesc[id],'图标对应道具配置缺失: '..tostring(id))
    out.kind='score';out.subtype=d.Type;out.name=d.Name
    if not out.name or out.name==''then out.name=d.Desc end
    if (not out.name or out.name=='')and d.Type==2 then
      local hero=assert(card_hero_desc[d.HeroID],'碎片对应角色配置缺失')
      out.name=hero.Name..'碎片' -- HeroID is artwork/compose target, NOT grant ID.
    end
    if not out.name or out.name==''then out.name='道具 '..id end
  elseif kind==ItemType.CARD then
    local d=assert(card_hero_desc[id],'图标对应卡牌配置缺失')
    assert(d.MaxLevel>=1,'奖励卡牌等级配置无效');out.kind='card';out.name=d.Name
  elseif kind==ItemType.POINTS_TYPE then
    local d=assert(PointsType[id],'积分账户配置缺失');out.kind='points';out.name=d.Name
  else error('原图标资源类型尚无可确认的星级发奖规则: '..tostring(icon))end
  return out
end
function P.fallback(a)
  local item=P.describe(a.IconID);local n=P.amount(a.Display);local basis='original-icon/config/explicit-display'
  if not n and a.LootID and a.LootID>0 then
    local found,conflict
    for _,chapter in pairs(card_mission_award_desc)do for _,other in ipairs(chapter.AwardList)do
      if other.Cond>0 and other.LootID==a.LootID then
        local amount=P.amount(other.Display);local ok,resource=pcall(P.describe,other.IconID)
        if amount and ok and resource.kind==item.kind and resource.id==item.id then
          if found and found~=amount then conflict=true end;found=amount
        end
      end
    end end
    if not conflict and found then n=found;basis='same-LootID/same-resource/consistent-explicit-display'end
  end
  if not n and a.Display=='' and singleIconLoot[a.LootID]==a.IconID then
    n=1;basis='offline-single-icon-quantity'
  end
  assert(n,item.name..'：缺少可确认的奖励数量（LootID '..tostring(a.LootID)..'）；未发奖，领取资格保留')
  local out={by=0,tb=0,ap=0,xp=0,items={},source='display-'..item.kind,
    icon=a.IconID,display=P.amount(a.Display)and a.Display or tostring(n),name=item.name,basis=basis}
  if item.kind=='tb'or item.kind=='by'or item.kind=='ap'then out[item.kind]=n
  else out.items={{kind=item.kind,id=item.id,n=n,level=item.kind=='card'and 1 or nil}}end
  return out
end
return P
