-- Centralized HAVOC old-round history cleanup.
-- The offline engine kept per-round detail forever (havocOffline.archive), plus
-- equipment/card-reward receipts keyed by round. Those grow unboundedly with
-- every reset and are only ever read as a single-key dedup probe, never as an
-- iterator. This module prunes everything for rounds strictly older than the
-- CURRENT round, leaving the live RNG seed/draws and the current round's own
-- detail intact. It is deliberately the single cleanup point (no scatter).
--
-- Identity is the round number (l.round / the key's round prefix), never the
-- date, a string sort, or iteration order.
local H={version=2}
local T=require('offline/Tasks')

local function uint(v)return type(v)=='number'and v%1==0 and v>=0 end

-- Parse the 'round' prefix out of a receipt key "round:map:node".
local function keyRound(key)
  if type(key)~='string'then return nil end
  local r=key:match('^(%d+):')
  return r and tonumber(r)or nil
end

-- Keep only receipts whose round == the current round. Round is authoritative:
-- a receipt whose round prefix is OLDER than current is dead detail.
local function pruneReceiptsWhenClosed(ledger,currentRound)
  -- ledger may be nil (no round ever claimed). Preserve seed/draws/policy.
  if not ledger then return false end
  local receipts=ledger.receipts
  if type(receipts)~='table'then return false end
  local removals=0
  for key in pairs(receipts)do
    local r=keyRound(key)
    -- Receipt round must be a positive integer; anything not attributable to a
    -- properly formed round key is kept and must be reported, never guessed.
    if r and r>0 and r<currentRound then
      receipts[key]=nil;removals=removals+1
    end
  end
  return removals>0
end

-- Prune havocOffline.archive to nothing for finished rounds. archive holds the
-- finished round's claims/wins/legacy/dieinsts; nothing consumes it, so we drop
-- every entry whose round is older than the current round. The current round is
-- the only round with live detail.
local function pruneArchiveWhenClosed(roundLedger,currentRound)
  if not roundLedger then return false end
  local archive=roundLedger.archive
  if type(archive)~='table'then return false end
  local removals=0
  for key in pairs(archive)do
    local r=tonumber(key)
    -- Keys are tostring(round). Any key that is not the current round is a
    -- finished round and may be dropped. Keep only current-round live detail
    -- (which under normal reset never lands in archive, but defensively keep it).
    if r and r>0 and r<currentRound then
      archive[key]=nil;removals=removals+1
    end
  end
  return removals>0
end

-- Clean the two receipt ledgers for the given current round. Returns whether any
-- receipt was removed. 'round' must be the CURRENT round number (>0).
function H.pruneReceipts(state,round)
  local current=assert(uint(round)and round>0,'当前轮次无效') and round
  local a=false
  local eq=state.havocEquipment
  if eq then
    if pruneReceiptsWhenClosed(eq,current)then a=true end
  end
  local cr=state.havocCardRewards
  if cr then
    if pruneReceiptsWhenClosed(cr,current)then a=true end
  end
  return a
end

-- Clean havocOffline.archive for the given current round.
function H.pruneArchive(state,round)
  local current=assert(uint(round)and round>0,'当前轮次无效') and round
  local lo=state.havocOffline
  if not lo then return false end
  return pruneArchiveWhenClosed(lo,current)
end

-- One-call prune of all old-round detail for the CURRENT round. Returns removed
-- counts, and only ever drops detail for rounds strictly older than 'round'.
function H.prune(state,round)
  local current=assert(uint(round)and round>0,'当前轮次无效') and round
  local eq=state.havocEquipment;local cr=state.havocCardRewards;local lo=state.havocOffline
  local eqRemoved=eq and pruneReceiptsWhenClosed(eq,current)or false
  local crRemoved=cr and pruneReceiptsWhenClosed(cr,current)or false
  local archRemoved=lo and pruneArchiveWhenClosed(lo,current)or false
  if eqRemoved or crRemoved or archRemoved then
    -- Preserve the live RNG high-water/seed continuity implicitly: prune only
    -- touched 'receipts'/'archive', never 'seed'/'draws'/'policy'/round fields.
    return {equipment=eqRemoved and 1 or 0,cardRewards=crRemoved and 1 or 0,archive=archRemoved and 1 or 0}
  end
  return nil
end

-- Preserve the global instance-ID high-water so deleting old receipts/dieinsts
-- that reference a now-consumed card can never make its ID reusable. The offline
-- high-water is role.maxCardInstID plus every live card/warehouse/fight card;
-- receipts and archive are NOT part of I.highWater, so a deleted referenced ID is
-- only safe if role.maxCardInstID already covers it. This verifies and bumps it.
function H.protectInstances(state)
  local I=require('offline/CardInstances')
  local top=I.highWater(state)
  local prev=state.role.maxCardInstID or 0
  -- Archive dieinsts and receipt instIDs may reference consumed cards.
  local lo=state.havocOffline
  if lo and type(lo.archive)=='table'then
    for _,entry in pairs(lo.archive)do
      if type(entry)=='table'and type(entry.dieinsts)=='table'then
        for _,id in ipairs(entry.dieinsts)do if uint(id)then top=math.max(top,id)end end
      end
    end
  end
  local eq=state.havocEquipment
  if eq and type(eq.receipts)=='table'then
    -- equipment receipts store score IDs (no instIDs), so no instance scan.
  end
  -- card-reward receipts store card instIDs that may have since been sold/consumed.
  local cr=state.havocCardRewards
  if cr and type(cr.receipts)=='table'then
    for _,entry in pairs(cr.receipts)do
      if type(entry)=='table'and type(entry.cards)=='table'then
        for _,c in ipairs(entry.cards)do
          if type(c)=='table'and uint(c.instID)then top=math.max(top,c.instID)end
        end
      end
    end
  end
  -- a finished/normal fight may archive drops as well; I.highWater covers state.fight.
  if top>prev then state.role.maxCardInstID=top end
  return top>prev
end

-- One-time, version-marked migration for saves that already accumulated old
-- rounds before this build. Preserves instance high-water, prunes all detail for
-- rounds strictly older than the current round, marks the migration version, and
-- is a no-op afterwards (so re-login / query / restart never re-run the full pass).
function H.migrate(state)
  -- Guard: this migration version runs exactly once; a later bump re-runs.
  if (state.havocHistoryVersion or 0)>=H.version then return false end
  -- Current round is the authoritative identity; a save with no valid round is
  -- left untouched (we must not invent one). No round detail is dropped then.
  local lo=state.havocOffline
  if not lo or type(lo.round)~='number'or not(lo.round>0)then
    state.havocHistoryVersion=H.version;return true  -- mark, but prune nothing
  end
  local protected=H.protectInstances(state)
  local removed=H.prune(state,lo.round)or {}
  state.havocHistoryVersion=H.version
  -- A migration prune never grants/charges/alters the current round or resources.
  if protected or removed.equipment or removed.cardRewards or removed.archive then return true end
  return false
end

-- Idempotent login-time sweep (also after migration): ensures any detail older
-- than the current round is gone whenever the save is opened, without re-running
-- the full migration. Never grants/charges/alters current-round progress.
function H.onLogin(state)
  local lo=state.havocOffline
  if not lo or type(lo.round)~='number'or not(lo.round>0)then return false end
  local removed=H.prune(state,lo.round)
  return removed~=nil
end

return H

