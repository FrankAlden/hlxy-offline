-- Stored war replay records are append/replace-only. LocalWar.replay/last
-- return deep copies; rendering/playback never receives the stored record.
-- Reuse their Lua literal text while the same immutable record is retained.
-- The list itself stays uncached: insertions, trimming and order still serialize.
local M={}
local function immutableStamp(record)return record end
function M.prepare(state)
 local modes=state and state.localWar and state.localWar.modes
 if not modes then return end
 local codec=require('offline/SaveCodec')
 for key,mode in pairs(modes)do
  local function register(record)
   if type(record)=='table'and record.mode==key and record.ticket and record.battle then
    codec.memoize(record,immutableStamp)
   end
  end
  register(mode.last)
  for _,record in ipairs(mode.challengeReplays or{})do register(record)end
  for _,record in ipairs(mode.relayReplays or{})do register(record)end
 end
end
return M
