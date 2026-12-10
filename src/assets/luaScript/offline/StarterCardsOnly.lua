local U={version=1}
local function backup(O,source)
 if not source then return nil end
 local f=assert(io.open(source,'rb'),'无法读取卡牌重置前存档');local raw=f:read('*a');assert(f:close())
 local dest=O.path()..'.before-starter-cards-v128'
 local old=io.open(dest,'rb')
 if old then local data=old:read('*a');old:close();assert(data==raw,'已有卡牌备份不同，停止重置以保护存档');return dest end
 f=assert(io.open(dest..'.tmp','wb'));assert(f:write(raw));assert(f:flush());assert(f:close())
 assert(os.rename(dest..'.tmp',dest),'卡牌重置备份提交失败')
 f=assert(io.open(dest,'rb'));local check=f:read('*a');f:close();assert(check==raw,'卡牌备份核验失败')
 return dest
end
function U.migrate(O,s,source)
 if s.starterCardsOnlyVersion==U.version then return false end
 local saved=backup(O,source)
 require('restable/card_init');require('offline/CardInstances').migrate(s)
 s.role.maxCardInstID=require('offline/CardInstances').highWater(s)
 -- Preserve the high-water mark, training and all committed activity progress.
 s.cards={};s.warehouse={};s.team={};s.fight=nil
 local I=require('offline/CardInstances')
 for _,entry in ipairs(card_init[0].Card)do if entry.ID~=0 and entry.IsInTeam==1 then
  local c=O.card(entry.ID,entry.Level,I.allocate(s));local h=card_hero_desc[c.resID]
  c.hp=math.floor(h.InitHP+c.level*h.HPGrow/1000);c.atk=math.floor(h.InitAtk+c.level*h.AtkGrow/1000)
  s.cards[#s.cards+1]=c;s.team[#s.team+1]={instID=c.instID,arrayPos=#s.team+1,gid=s.role.gid}
  require('offline/MainCardProtection').set(s,c.instID,false)
 end end
 assert(#s.cards==3,'三张新手卡配置无效');s.leader=s.cards[2].instID
 if s.localWorldArena then
  s.localWorldArena.teams={};s.localWorldArena.defTeams=nil;s.localWorldArena.pending=nil
  s.localWorldArena.attackPresetVersion=nil;s.localWorldArena.attackSaved=nil
 end
 if s.localArena then s.localArena.pending=nil;s.localArena.attackTeam=nil end
 require('offline/Inventory').index(s);require('offline/CardIndex').invalidate(s)
 require('offline/BattlePower').invalidate(s);require('offline/Assemble').refresh(s)
 s.starterCardsOnlyVersion=U.version;s.starterCardsOnlyBackup=saved or ''
 return true
end
return U
