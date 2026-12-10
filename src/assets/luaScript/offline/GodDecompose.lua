-- Explicitly requested character families. New recipes are presentation data
-- as well as server rules, so the original detail/review UIs quote the same
-- fees and rewards used by CardDecompose's existing transaction.
local G={fragments=60,families={130,140,150,213,214,309,313,406,412,414},forms={}}
function G.install()
  require('restable/card_hero_desc');require('restable/card_upclassconsume')
  require('restable/card_decompose');require('offline/MaxEvolutionForms')
  for _,family in ipairs(G.families)do
    local base=21500000+family
    local weights={[base]=1};local id=base;local visited={}
    while id~=0 do
      assert(not visited[id],'神卡进化配方存在循环');visited[id]=true
      local h=assert(card_hero_desc[id],'神卡形态不存在')
      assert(h.Type==1 and h.ID%1000==family,'神卡进化系列不匹配')
      local key=10000000+id
      local old=card_decompose[key]
      local recipe={ID=key,CardID=id,CostTB=old and old.CostTB or 0,
        CostBy=old and old.CostBy or 0,ScoreNum=id==base and G.fragments or 0,
        CondID=0,CondNum=0,CardList={{NewID=0,NewNum=0},{NewID=0,NewNum=0},{NewID=0,NewNum=0}}}
      if id~=base then recipe.CardList[1]={NewID=base,NewNum=assert(weights[id])}end
      -- Existing enhanced-card decomposition fees are retained. Newly opened
      -- forms add no fee; equipment, runes, materials and currency are not refunded.
      card_decompose[key]=recipe
      G.forms[id]={base=base,count=weights[id],initial=id==base}
      local nextID=h.NextID or 0
      if nextID~=0 then
        local consume=assert(card_upclassconsume[h.ConsumeID],'神卡进化材料配置不存在')
        local count=weights[id]
        for i=1,5 do
          local material=consume.Card[i]or 0
          if material~=0 then
            local m=assert(card_hero_desc[material],'神卡进化材料卡不存在')
            if m.Type==1 and material%1000==family then
              local amount=assert(weights[material],'神卡材料无法折算为初级卡')
              local alternate=consume.CardBak[i]or 0
              if alternate~=0 then
                assert(weights[alternate]==amount,'神卡备用材料折算数量不一致')
              end
              count=count+amount
            end
          end
        end
        weights[nextID]=count
      end
      id=nextID
    end
  end
  return G
end
function G.handles(h)return h and h.Type==1 and G.forms[h.ID]~=nil or false end
return G.install()
