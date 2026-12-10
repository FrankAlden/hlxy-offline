-- One committed SWEEP packet, original per-clear rewards/animations intact.
local P={}
function P.updateAwards(results)
  local added=false
  for _,award in ipairs(results)do
    for _,card in ipairs(award.cards.list)do
      CardLogic:AddCard(card);added=true
    end
    -- Preserve original score/point handlers and their order. Cards are already
    -- inserted, but expensive visible-list sorting/broadcast waits for the batch.
    LootLogic.updateAwardsData({cards={list={}},jifen=award.jifen,points=award.points})
  end
  if added then
    CardLogic:UpdateShowList()
    EventMgr:postEvent(EVENTTYPE_CARD,EVENTID_CARD_INSERT_CARD)
  end
end
return P
