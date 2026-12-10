-- Unified active-cycle module (§七). Two axes are kept separate:
--   * NATURAL cycle   — each subsystem computes its own from the REAL clock
--                       (shop period/day, fairyland window, havoc day/reset, stage counters).
--   * ACTIVE ROUND    — a PLAYER-ACTIVATED cycle, an independent, strictly increasing
--                       identity. Manual rounds never move a natural marker (so natural
--                       expiry still fires), never write a forged server date, and never
--                       preempt or mask a natural boundary.
-- The active-round identity and an operation serial together form the dedup key;
-- old receipts are never deleted to allow a next operation.
local P={version=1}
local function uint(n)return type(n)=='number'and n>=0 and n%1==0 and n<=4294967295 end

-- First enable only creates the necessary compat fields; repeat login/restart no-ops.
function P.init(O)
  local s=O.state
  if s.period==nil then
    s.period={version=P.version,activeRound=0,steps={}}
    return true
  end
  assert(s.period.version==P.version and uint(s.period.activeRound) and type(s.period.steps)=='table',
    '周期存档版本无效')
  return false
end

function P.activeRound(O)
  P.init(O);return O.state.period.activeRound
end

-- A new player round. Bump once per accepted operation; the caller persists via the
-- normal transaction/save boundary. Multiple legal rounds can occur in a real day.
function P.nextRound(O)
  P.init(O)
  local r=O.state.period.activeRound+1
  assert(r>0 and r<=2147483647,'主动轮次超出存档范围')
  O.state.period.activeRound=r
  return r
end

-- Round identity + op serial dedup key. Never delete old receipts for a new round.
function P.dedupKey(round,serial)
  assert(uint(round)and uint(serial)and serial>0,'周期去重键无效')
  return tostring(round)..':'..tostring(serial)
end

-- Per-subsystem "last applied active round" marker.
function P.lastStep(O,key)
  P.init(O);return O.state.period.steps[key]
end
function P.markStep(O,key,round)
  P.init(O);O.state.period.steps[key]=round
end

-- Unified boundary test shared by natural + manual: only refresh when the NATURAL
-- marker has advanced; a manual round does not advance it, so a natural rollover is
-- never skipped and the same boundary cannot double-refresh.
function P.naturalDue(lastNatural,currentNatural)
  return currentNatural>lastNatural
end

-- Migration: no auto-restore of quota/rewards/cycles; only create compat fields once.
function P.migrate(O)
  return P.init(O)
end

return P
