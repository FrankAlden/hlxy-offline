-- Deterministic greedy recommendation using the existing team BP formula.
-- This is not a claim of exhaustive optimal combat against every opponent.
local R={version=1};local Work=require('offline/TrustWork');local B=require('offline/BattlePower');local T=require('offline/Tasks')
local function fingerprint(value,omitInstance)
 if type(value)=='number'then return 'number:'..string.format('%.17g',value)end
 if type(value)=='string'then return 'string:'..string.format('%q',value)end
 if type(value)~='table'then return type(value)..':'..tostring(value)end
 local keys={};for k in pairs(value)do if not omitInstance or k~='instID'then keys[#keys+1]=k end end
 table.sort(keys,function(a,b)return tostring(a)<tostring(b)end)
 local out={};for _,k in ipairs(keys)do out[#out+1]=fingerprint(k)..'='..fingerprint(value[k])end
 return '{'..table.concat(out,';')..'}'
end
local function build(O)
 local pool={};for _,c in ipairs(O.state.cards)do local h=card_hero_desc[c.resID]
  if h and(h.Type==1 or h.Type==2)then pool[#pool+1]=c end
 end
 assert(#pool>=5,'至少需要五张可用卡牌，才能默认组成五队')
 table.sort(pool,function(a,b)return a.instID<b.instID end)
 local fingerprints={};for _,c in ipairs(pool)do fingerprints[c.instID]=fingerprint(c,true)end
 local teams={};for i=1,5 do teams[i]={members={}}end
 -- With fewer than 25 cards, reserve at least one for every team.
 local sizes={};local count=math.min(25,#pool)
 for i=1,5 do sizes[i]=math.floor(count/5)+(i<=count%5 and 1 or 0)end
 for i,team in ipairs(teams)do
  local seen={}
  for pos=1,sizes[i]do
   local best,score;local equivalent={}
   for j,c in ipairs(pool)do if not seen[require('offline/DeploymentUnique').key(c)or c.resID]then
    local signature=fingerprints[c.instID];local bp=equivalent[signature]
    if bp==nil then
     local members=T.clone(team.members);members[#members+1]={instID=c.instID,arrayPos=pos}
     bp=B.calculate(O.state,members,team.leader or c.instID);equivalent[signature]=bp
    end
    Work.check('world-roster-candidate',true)
    if not best or bp>score or(bp==score and c.level>pool[best].level)then best,score=j,bp end
   end end
   if not best then break end
   local c=table.remove(pool,best);seen[require('offline/DeploymentUnique').key(c)or c.resID]=true
   team.members[#team.members+1]={instID=c.instID,arrayPos=pos};team.leader=team.leader or c.instID
  end
  assert(#team.members>0,'可用角色形态不足，请手动设置五队')
  local bestBP=-1
  for _,m in ipairs(team.members)do
   local bp=B.calculate(O.state,team.members,m.instID)
   Work.check('world-roster-leader',true)
   if bp>bestBP then bestBP=bp;team.leader=m.instID end
  end
  team.recommendedBP=bestBP
 end
 -- Strongest recommended squads go first in the first-to-three series.
 table.sort(teams,function(a,b)if a.recommendedBP==b.recommendedBP then return a.leader<b.leader end;return a.recommendedBP>b.recommendedBP end)
 return teams
end
-- One immutable-table read scope for the whole recommendation, rather than
-- rescanning all static tables for each trial lineup. No disk writes here.
function R.build(O)return require('offline/TrumpEffectCatalog').withStatic(build,O)end
return R
