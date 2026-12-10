-- Presentation only. The native PNG loader consumes RGB .jpg + alpha A.jpg.
-- Custom full-card portraits remain visually identical inside and outside a
-- fight; retained textures cover scene departure without touching game state.
local A={}
local paths={
 -- The original and evolved Bull have separate artwork and actor keys.
 [21614100]='cardImage/image/home/bull_7096_rgba.png',
 [21615100]='cardImage/image/big/bossimage_99500.png',
 [21615400]='cardImage/image/big/bossimage_99400.png',
 [21615301]='cardImage/image/big/bossimage_99401.png',
 [21615303]='cardImage/image/big/bossimage_99403.png',
 [21615406]='cardImage/image/big/bossimage_99406.png'
}
local textures={}
for id,d in pairs(require('offline/EvolutionArt').entries)do paths[id]=d.path end
function A.handles(id)return paths[id]~=nil end
local framePath='H2EffectCcbRes/s_chengka/s_chengka.png'
local frameTexture
local function requested(result)
 local wanted={}
 local array=result and result.array
 if not array then return wanted end
 for _,side in ipairs({array.selfArray or {},array.enemyArray or {}})do
  for i=1,#side do
   local id=side[i].resid
   if require('offline/PutiCostume').classic(id)then id=id-1000 end
   if paths[id]then wanted[id]=true end
   local monster=card_monster_desc and card_monster_desc[id]
   if monster then
    local heroID=monster.HeroResID4MonsterImage
    if require('offline/PutiCostume').classic(heroID)then heroID=heroID-1000 end
    if paths[heroID]then wanted[heroID]=true end
   end
  end
 end;return wanted
end
local function needed(result)return next(requested(result))~=nil end
local function load(result)
 if not frameTexture then
  local value=CCTextureCache:sharedTextureCache():addImage(framePath)
  if not value then return false end
  value:retain();frameTexture=value
 end
 for id in pairs(requested(result))do if not textures[id]then
  local value=CCTextureCache:sharedTextureCache():addImage(paths[id])
  if not value then return false end
  value:retain();textures[id]=value
 end end
 return true
end
function A.release()
 for id,texture in pairs(textures)do texture:release();textures[id]=nil end
 if frameTexture then frameTexture:release();frameTexture=nil end
 -- Original texture-cache purge releases unused images; live sprites own theirs.
end
local function unlock(owner,result)
 require('offline/Challenges').release()
 if result and result.type==card_cs_pb.PK_HAVOC then require('offline/Havoc').release()end
 if owner then owner.bClickFight=false end
 if ReconnectMgr then ReconnectMgr:RemoveReconnectingLayer()end
end
local function warning()
 messagebox:create1('卡面加载失败','自定义卡面未能加载，请重试。已经结算的战斗不会再次扣费或发奖。')
end
function A.beforeDeparture(owner,result)
 if not needed(result)or load(result)then
  if owner._whiteDragonPending then owner.bClickFight=true end
  owner._whiteDragonPending=nil
  return true
 end
 -- Result has already committed. Next click retries only the original animation.
 owner._whiteDragonPending=result
 unlock(owner,result);warning();return false
end
function A.retry(owner,result)
 if not owner._whiteDragonPending then return false end
 if owner._whiteDragonPending~=result then A.clear(owner);return false end
 owner.CardEnterFight();return true
end
function A.clear(owner)
 owner._whiteDragonPending=nil;A.release()
end
function A.beforeScene(result,pvp)
 if not needed(result)or load(result)then return true end
 unlock(nil,result)
 local scene=CCDirector:sharedDirector():getRunningScene()
 messagebox:create4('卡面加载失败','自定义卡面未能加载。是否重新加载已结算的战斗？',function()
  local current=pvp and Fightsystem.pvpMsgResult or Fightsystem.msg_cardFightResult
  if current~=result or CCDirector:sharedDirector():getRunningScene()~=scene then return end
  if pvp then Fightsystem:PVP_EnterFight()else Fightsystem:EnterFight()end
 end)
 -- No scene replacement, fake result, resource write, or new request on failure.
 return false
end
function A.create(id)
 id=id or 21615400
 local path=assert(paths[id],'未知自定义动态卡面 '..tostring(id))
 -- Expected to be prepared before departure or scene replacement. Keep a final
 -- checked load for other original consumers (e.g. a card preview).
 local value=textures[id]or CCTextureCache:sharedTextureCache():addImage(path)
 assert(value,'自定义动态卡面加载失败：'..path)
 local bgValue=frameTexture or CCTextureCache:sharedTextureCache():addImage(framePath)
 assert(bgValue,'自定义战斗卡框加载失败')
 local picture=assert(CCSprite:createWithTexture(value),'自定义动态卡面节点创建失败')
 local root=CCSprite:create()
 local background=assert(CCSprite:createWithTexture(bgValue),'自定义战斗卡底板创建失败')
 -- Match s_wukong.ccbi exactly: the complete frame is the first child at
 -- (-11,-7), behind all character/effect sprites.  Its tiny 1.01 breathing
 -- pulse is part of the original card animation; no foreground frame is used.
 background:setPosition(ccp(-11,-7));background:setScale(1.01);root:addChild(background,-2)
 local frameBreath=CCArray:create()
 frameBreath:addObject(CCScaleTo:create(1.333333,1.0))
 frameBreath:addObject(CCScaleTo:create(1.333333,1.01))
 background:runAction(CCRepeatForever:create(CCSequence:create(frameBreath)))
 local scale=id==21615400 and 0.92 or 0.78
 local custom=require('offline/EvolutionArt').entries[id]
 if custom then scale=scale*500/custom.height end
 -- Match teammate body prominence with a moderate frame overhang and aligned feet.
 local portraitY=id==21615400 and 32 or 18
 picture:setScale(scale);picture:setPosition(ccp(id==21615400 and -9 or 0,portraitY))
 root:addChild(picture,0)
 local steps=CCArray:create()
 steps:addObject(CCMoveBy:create(1.35,ccp(0,3)))
 steps:addObject(CCMoveBy:create(1.35,ccp(0,-3)))
 picture:runAction(CCRepeatForever:create(CCSequence:create(steps)))
 local breath=CCArray:create()
 breath:addObject(CCScaleTo:create(1.35,scale*1.025))
 breath:addObject(CCScaleTo:create(1.35,scale))
 picture:runAction(CCRepeatForever:create(CCSequence:create(breath)))
 -- Cocos owns this one native action; no per-frame Lua or gameplay access.
 return root
end
return A
