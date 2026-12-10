-- Restores Fofa evolution forms described by the bundled level-13/14
-- text but missing from this old client's card rows.  Existing forms reuse the
-- old Max artwork; the restored forms use their supplied evolved portraits.
local M={version=7,ids={bull=21615100,yangjian=21615301,shaseng=21615303,rulai=21615406,zixia=21615300},
  orangeSale={base=5000,perLevel=500}}

local function clone(v)
  if type(v)~='table'then return v end
  local out={};for k,x in pairs(v)do out[k]=clone(x)end;return out
end

local function add(oldID,newID,name,normalSkill)
  local old=assert(card_hero_desc[oldID],'缺少六星满阶原型卡 '..oldID)
  assert(card_hero_desc[newID]==nil or card_hero_desc[newID].Name==name,'领悟形态ID冲突 '..newID)
  if not card_hero_desc[newID]then
    local d=clone(old)
    d.ID=newID;d.Name=name;d.StrenLevel=5;d.MaxLevel=120;d.NextID=0;d.ConsumeID=0
    d.NeedReput=40;d.AssembleType=4
    d.InitHP=math.floor(d.InitHP*1.1);d.HPGrow=math.floor(d.HPGrow*1.1)
    d.InitAtk=math.floor(d.InitAtk*1.1);d.AtkGrow=math.floor(d.AtkGrow*1.1)
    if normalSkill then d.FofaNormalSkillID=normalSkill end
    d.Desc=name..'。由对应六星满阶主角在佛法第四阶段领悟进化；本离线版复用原六星满阶形象。'
    card_hero_desc[newID]=d
  end
  old.NextID=newID;old.NextLevel=old.MaxLevel;old.ConsumeID=oldID;old.CanUpclass=1
end

local function addConsume(oldID)
  local template=assert(card_upclassconsume[21614302],'缺少悟空105到120级进化材料模板')
  assert(card_upclassconsume[oldID]==nil,'恢复的进化材料ID与原表冲突 '..oldID)
  local consume=clone(template);consume.ID=oldID;card_upclassconsume[oldID]=consume
end

function M.install()
  require('restable/card_hero_desc');require('restable/card_active_skill_desc');require('restable/card_upclassconsume')
  -- Independent skill rows keep original shared resources and stored battles valid.
  local function skill(source,id,name,desc)
    assert(card_active_skill_desc[id]==nil,'进化技能ID冲突 '..id)
    local d=clone(assert(card_active_skill_desc[source]))
    d.ID=id;d.Name=name;d.Desc=desc
    card_active_skill_desc[id]=d
  end
  skill(11100010,11730112,'真武','对敌方全体使用物理攻击，附带洞察：伤害降低50%，持续2回合；禁止吸血、被动回血、水盾转化等特殊恢复，不影响主动技能治疗。')
  card_active_skill_desc[11730112].TargetLogic=6
  skill(11400033,11730310,'撼地','对敌方单体进行物理攻击，附带自身当前生命100%的无视防御物理伤害。')
  skill(11100030,11730010,'紫青破幻','对敌方后排使用物理攻击，普通技能伤害提高50%，命中后清除目标所有可驱散的增益效果；后排无人时攻击前排。')
  card_active_skill_desc[11730010].TargetLogic=2
  add(21614100,M.ids.bull,'牛魔·血魂狂徒')
  add(21614301,M.ids.yangjian,'杨戬·二郎神君',11730112)
  add(21614303,M.ids.shaseng,'沙僧·金身罗汉',11730310)
  add(21614406,M.ids.rulai,'如来·圣佛之祖')
  add(21614300,M.ids.zixia,'紫霞·紫青剑仙',11730010)
  for _,oldID in ipairs({21614100,21614301,21614303,21614406,21614300})do addConsume(oldID)end
  -- Original six-star rows deliberately have zero prices.  Give every orange
  -- leading-role card one consistent positive price so it appears in the
  -- normal manual sale list and the server-side sale validation agrees.
  for _,h in pairs(card_hero_desc)do if h.Type==1 and h.Star>=6 and h.SellBasePrice==0 and h.SellPriceIndx==0 then
    h.SellBasePrice=M.orangeSale.base;h.SellPriceIndx=M.orangeSale.perLevel
  end end
  card_hero_desc[M.ids.yangjian].AvatarID=99401
  card_hero_desc[M.ids.yangjian].Desc='杨戬·二郎神君。由对应六星满阶主角在佛法第四阶段领悟进化；局内外使用同一进化形象。'
  card_hero_desc[M.ids.shaseng].AvatarID=99403
  card_hero_desc[M.ids.shaseng].Desc='沙僧·金身罗汉。由对应六星满阶主角在佛法第四阶段领悟进化；局内外使用同一进化形象。'
  card_hero_desc[M.ids.rulai].AvatarID=99406
  card_hero_desc[M.ids.rulai].Desc='如来·圣佛之祖。佛法十四重后由满阶如来进化；战斗形象沿用如来的完整动态动作资源。'
  card_hero_desc[M.ids.bull].AvatarID=99500
  card_hero_desc[M.ids.bull].Desc='牛魔·血魂狂徒。由105级牛魔在佛法第四阶段进化；拥有独立的120级属性与烈焰形象。'
  local C=require('offline/FofaEffectCatalog')
  -- A single experimental evolution. Keep series identity, bonds and the
  -- original fully animated avatar; do not migrate existing 105-level cards.
  local zixiaText='开启进化【紫霞·紫青剑仙】，等级上限提升至120级。普通技能替换为【紫青破幻】：攻击敌方后排，后排无人时攻击前排；普通技能伤害提高50%，命中后清除目标所有可驱散的增益效果。保留前三阶段佛法效果；不可驱散的增益不受影响。'
  card_hero_desc[M.ids.zixia].Desc='紫霞·紫青剑仙。105级六星满阶且佛法十三重后可进化；局内外使用原版画风的新进化卡面，战斗保持呼吸浮动。'
  fofa_desc[300].LevelEffectDesc[4]=zixiaText
  local zs=assert(C.data[300].stages[4])
  zs.text=zixiaText;zs.available=true;zs.unavailable=''
  zs.effects={{kind='normalSwitch'},{kind='normalIncrease',percent=50},{kind='normalDispel'}}
  C.data[300].evolvedIDs={M.ids.zixia}
  -- The bundled table seals three otherwise complete character profiles.
  -- Their books, thresholds and effects are all present, so expose them in
  -- both the original UI table and the reviewed battle-effect catalog.
  for character,d in pairs(fofa_desc)do
    if d.IsSeal==1 then d.IsSeal=0;if C.data[character]then C.data[character].sealed=false end end
  end
  for character,id in pairs({[100]=M.ids.bull,[301]=M.ids.yangjian,[303]=M.ids.shaseng,[406]=M.ids.rulai})do
    local d=assert(C.data[character]);local stage=assert(d.stages[4])
    d.evolvedIDs={id};stage.available=true;stage.unavailable=''
  end
  require('offline/ExpandedEvolution').install(add,addConsume,skill,C)
  -- Retain the v216 profile for encounters already saved and for the
  -- level-13 form while an existing owner advances it to level 14.
  C.legacyChangE=clone(C.data[200])
  local change=assert(card_hero_desc[21615200])
  C.legacyChangENormal=change.FofaNormalSkillID
  local text='佛法十四重开启进化【嫦娥·太阴素娥】。普通技能【桂魄】随机攻击两名敌人、驱散可驱散的增益，并为生命比例最低的一名队友恢复生命。必杀的【闭月】同时作用于自己及生命比例最低的一名其他队友。'
  change.Name='嫦娥·太阴素娥'
  change.Desc=text
  change.FofaNormalSkillID=11740201
  local stage=C.data[200].stages[4]
  stage.unlock=14
  stage.text=text
  stage.effects={{kind='normalHealLowest',percent=100},{kind='extraBiyue'}}
  fofa_desc[200].EffectActiveID[4]=14
  fofa_desc[200].LevelEffectDesc[4]=text
  skill(11100241,11740201,'桂魄','法术攻击随机两名敌人，驱散可驱散的增益，并为生命比例最低的一名队友回复生命。')
  skill(11200171,11740202,'高级仙霖','回复全体队友生命，并为自身及生命比例最低的一名其他队友附加闭月，法抗与韧性提高50%。')

  skill(11200201,11740611,'轮回之劫','死亡后恢复100%生命并立即复活，无视封印，每场最多触发两次。')
  local reincarnate=card_active_skill_desc[11740611]
  reincarnate.Effect=12;reincarnate.TargetLogic=0;reincarnate.UltiSkillRound=0
  reincarnate.UltiSkillPeriod=0;reincarnate.LogicDesc='死亡时触发'
  C.legacyEvolution={[200]=C.legacyChangE}
  require('offline/DizangEvolution').install(skill,C,clone)
  return M
end

return M.install()
