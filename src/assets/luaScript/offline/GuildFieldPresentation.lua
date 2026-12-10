-- Scene-owned presentation only. All scores and wins come from LocalWar receipts.
-- A result refresh does not recreate marching actors or restart their actions.
local G={}
function G.refresh(s,v)
 local p=s.guildPresentation;if not p or not s.live or not p.live or p.target~=s.selected then return false end
 if p.revision and v.revision and v.revision<p.revision then return true end
 local r=s.fieldRecord
 if r and p.ticket and r.ticket<p.ticket then return true end
 p.revision=v.revision or p.revision
 local ui=p.ui;local function set(k,x)if ui[k]then ui[k]:setString(tostring(x))end end
 set('selfGuildPoint',v.score);set('enemyGuildPoint',0);set('selfGuildMemScore',v.wins);set('enemyGuildMemScore',v.losses)
 if r and r.target==s.selected and(not p.ticket or r.ticket>=p.ticket)then
  set('entryTips',r.won and '上一场：胜利（已结算）'or '上一场：失利（已结算）')
  if r.ticket~=p.ticket then
   p.ticket=r.ticket;p.generation=p.generation+1;local generation=p.generation
   for _,node in ipairs(p.resultNodes)do node:stopAllActions();node:removeFromParentAndCleanup(true)end;p.resultNodes={}
   for i=1,2 do
    local file=i==1 and 'ccbi/gangfight_actor_wukong.ccbi'or 'ccbi/gangfight_actor_zhubajie.ccbi'
    local node=CCBReaderLoad(file,CCBProxy:create(),false,'')
    if node then
     p.resultNodes[#p.resultNodes+1]=node;node:setPosition(ccp(-10,i==1 and -260 or 260));p.avatar:addChild(node,50)
     local winner=(i==1)==r.won;local steps=CCArray:create();steps:addObject(CCMoveTo:create(2,ccp(-10,i==1 and -35 or 35)))
     steps:addObject(CCCallFunc:create(function()
      if not p.live or s.guildPresentation~=p or p.generation~=generation or not s.live then return end
      if not winner then node:setVisible(false)end
     end));node:runAction(CCSequence:create(steps))
    end
   end
  end
 else set('entryTips','点击下方传送阵出战')end
 return true
end
function G.attach(s,avatar,ui)
 G.close(s);s.guildPresentation={live=true,generation=1,avatar=avatar,ui=ui,target=s.selected,resultNodes={}}
end
function G.close(s)
 local p=s.guildPresentation;if not p then return end
 p.live=false;p.generation=p.generation+1
 for _,node in ipairs(p.resultNodes)do node:stopAllActions();node:removeFromParentAndCleanup(true)end
 p.resultNodes={}
 if p.avatar and p.avatar.stopAllActions then p.avatar:stopAllActions()end
 s.guildPresentation=nil
end
return G
