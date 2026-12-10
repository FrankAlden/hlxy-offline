-- Authored five-slot formations. IDs below are character IDs, so evolved
-- forms remain independent cards while satisfying the game's bond rules.
local B={auraID=13000045}
B.templates={
 {name='西游小分队',characters={110,302,120,303,400},groups={55002}},
 {name='三佛·唯吾独尊',characters={214,309,406,416,130},groups={53014,53009}},
 {name='四阴玉帝',characters={415,413,140,412,404},groups={54006}},
 {name='天地无极',characters={100,302,300,200,400},groups={55001}},
 {name='神魔撼天',characters={305,307,302,306,416},groups={54001}},
 {name='天崩地裂',characters={100,140,405,210,400},groups={55003,53007}},
 {name='莲步净土·弥勒',characters={214,301,120,130,400},groups={54002}},
 {name='四大天王·燃灯',characters={211,305,307,411,416},groups={54005}},
 {name='红莲暗炎·弥勒',characters={214,409,410,403,404},groups={54004}},
 {name='少男时代·燃灯',characters={308,303,304,120,416},groups={54003}},
 {name='波涛汹涌·玉帝',characters={100,140,405,401,400},groups={53001,53007}},
 {name='宠爱一生·玉帝',characters={100,140,405,200,400},groups={53002,53007}},
 {name='吉祥三宝·双猴',characters={100,302,306,403,401},groups={53008,53006}},
 {name='双龙戏珠·燃灯',characters={150,302,306,416,400},groups={53010}},
 {name='秘密行动·三佛',characters={214,305,304,406,416},groups={53005,53014}},
 {name='三阴·追忆',characters={413,301,404,412,130},groups={53011,53012}},
 {name='追忆·莲步净土',characters={120,301,412,130,400},groups={53012,54002}},
 {name='狂酒如瀑·玉帝',characters={312,100,304,140,416},groups={53013}},
 {name='见家长·仙翁',characters={210,302,300,200,400},groups={53004}},
 {name='色本是空·八戒',characters={110,303,120,401,400},groups={53003}},
 {name='灵山众佛',characters={214,309,406,130,301},groups={}},
 {name='仙庭天尊',characters={100,140,210,211,415},groups={}},
 {name='西行师徒',characters={110,302,303,120,150},groups={}},
 {name='天庭神将',characters={140,305,307,411,211},groups={}},
 {name='幽冥诸尊',characters={413,412,404,409,410},groups={}},
 {name='净土仙众',characters={214,301,120,130,406},groups={}},
 {name='五方豪杰',characters={100,110,140,214,416},groups={}},
 {name='龙宫群英',characters={150,302,306,401,405},groups={}},
 {name='破阵先锋',characters={302,305,307,312,416},groups={}},
 {name='瑶池仙缘',characters={120,130,200,301,400},groups={}},
 {name='三界神行',characters={100,150,210,304,413},groups={}},
 {name='凌霄战阵',characters={140,211,305,400,415},groups={}},
 {name='金身护法',characters={110,214,309,406,400},groups={}},
 {name='山海奇缘',characters={150,200,300,306,405},groups={}},
 {name='天魔斗法',characters={305,307,403,409,410},groups={}},
 {name='五灵仙阵',characters={120,130,301,308,412},groups={}},
 {name='云霄破敌',characters={100,140,302,304,411},groups={}},
 {name='玄门众仙',characters={200,210,211,300,415},groups={}},
 {name='灵台方寸',characters={110,120,130,302,416},groups={}},
 {name='星河神兵',characters={303,304,305,306,307},groups={}}
} 
function B.build(pool,serial,index)
 local by={}
 for _,c in ipairs(pool)do
  local id=c.resID%1000;local old=by[id]
  if not old or c.level>old.level or(c.level==old.level and c.resID>old.resID)then by[id]=c end
 end
 local first=(serial+index-2)%#B.templates+1
 local chosen,best,score
 for offset=0,#B.templates-1 do
  local t=B.templates[(first+offset-1)%#B.templates+1];local count=0
  for _,id in ipairs(t.characters)do if by[id]then count=count+1 end end
  if count==5 then chosen=t;break end
  if not best or count>score then best,score=t,count end
 end
 chosen=chosen or best
 local members,cards,seen={},{},{}
 local function add(c)
  if not c or seen[c.resID%1000]or #members==5 then return end
  seen[c.resID%1000]=true
  local v=require('offline/Tasks').clone(c)
  v.leaderSkillID=B.auraID;v.skillList={B.auraID};v.activeSkillPos=0
  members[#members+1]={instID=v.instID,arrayPos=#members+1};cards[#cards+1]=v
 end
 for _,id in ipairs(chosen.characters)do add(by[id])end
 -- Small/non-max saves may lack a complete template. Fill missing roles in
 -- a stable order, never invent unowned cards or include developer cards.
 for _,id in ipairs({416,130,400,110,214,302,100,406,140})do add(by[id])end
 for _,c in ipairs(pool)do add(c)end
 assert(#members>0,'没有可用的组合人机模板')
 local full=#cards==5
 for _,id in ipairs(chosen.characters)do if not seen[id]then full=false end end
 return {name=full and chosen.name or chosen.name..'·替补',members=members,cards=cards,leader=members[1].instID,groups=full and chosen.groups or{}}
end
return B
