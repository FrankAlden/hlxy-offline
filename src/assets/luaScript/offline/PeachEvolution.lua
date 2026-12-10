local P = {targets={24400401,24500402,24600404}, maxBatch=50}
local Economy = require('offline/FeatureEconomy')
local Cards = require('offline/CardActions')
local sources = {[24400401]=24300400,[24500402]=24400401,[24600404]=24500402}

function P.isTarget(id)
  return sources[id] ~= nil
end

function P.quote(O,id)
  require('restable/card_upclassconsume')
  local source = assert(sources[id],'蟠桃目标无效')
  local hero = assert(card_hero_desc[source])
  local recipe = assert(card_upclassconsume[hero.ConsumeID])
  assert(hero.NextID == id,'蟠桃进化配置已变化')
  local per = 1
  for _, material in ipairs(recipe.Card) do
    if material ~= 0 then
      assert(material == source,'蟠桃材料配置已变化')
      per = per + 1
    end
  end
  assert((recipe.ReplacerNum or 0)==0 and (recipe.FlyingNum or 0)==0,'蟠桃进化费用配置已变化')
  for _, item in ipairs(recipe.Fraction) do assert(item==0,'蟠桃进化道具配置已变化') end
  local ctx = Cards.saleContext(O)
  local eligible = {}
  for _, card in ipairs(O.state.cards) do
    if card.resID==source and Cards.eligible(O,card.instID,nil,ctx) then
      eligible[#eligible+1] = card.instID
    end
  end
  local gold = recipe.Gold or 0
  local affordable = gold>0 and math.floor(O.state.role.by/gold) or P.maxBatch
  return {source=source,per=per,gold=gold,eligible=eligible,
    limit=math.min(P.maxBatch,affordable,math.floor(#eligible/per))}
end

function P.execute(O,req)
  local pb = card_cs_pb
  local q = req.msg2s.compose
  Economy.run(O,req,function()
    local count = Economy.count(q.count,P.maxBatch)
    assert(q.num==0 and q.numReplacer==0,'蟠桃进化材料由本地配方结算')
    local quote = P.quote(O,q.ID)
    assert(count <= quote.limit,'可用蟠桃或金币不足')
    local consumed,messages = {},{}
    for i=1,count*quote.per do
      local id = quote.eligible[i]
      consumed[id] = true
      messages[#messages+1] = O.response(pb.REMOVE,'cardRemove',{instID=id})
    end
    Economy.money(O.state,'by',-count*quote.gold)
    Economy.card(O,q.ID,count)
    local kept = {}
    for _, card in ipairs(O.state.cards) do
      if not consumed[card.instID] then kept[#kept+1] = card end
    end
    O.state.cards = kept
    return {type=pb.COMPOSE,field='compose',payload={err=0,ID=q.ID,num=count},messages=messages}
  end)
end

return P
