-- v104: own-team skill resource preload, re-tuned so that it can never stutter.
--
-- v97 introduced this module (non-blocking preload of the team's skill resources).
-- On a real device the v97/v103 version loaded up to 48 *entries* per frame, and one
-- entry can be a CCB effect worth 150 KB .. 900 KB of textures (largest effect folders
-- 4.2 .. 4.9 MB).  That put several MB of decoding into a single frame: the recording of
-- v103 showed a 570 ms black frame, a 264 ms frozen battlefield and ~7 fps right after
-- entering a fight.
--
-- v104 keeps the same idea but changes *how* the work is spread:
--   1. adaptive rate: the number of entries per frame starts at 4 and is tuned from the
--      measured cost of the previous frame (1 .. 12), and an item is only started while
--      the current frame is still under P.budget - the budget is checked *before* loading
--      (v97 checked after, so an oversized first item blew the frame).
--   2. scene deferral: registration stays at ENTER_FIGHT (it only appends paths, <1 ms),
--      but the actual loading waits until the battle scene exists (Fightsystem.Layer_*),
--      so it never competes with scene construction / card-face creation.
--   3. first-use priority: the queue is ordered by the order in which *our* camp actually
--      casts in the already-computed battle result, so the resources of the first cast are
--      ready long before it plays - which is what keeps "first skill cast" smooth while
--      still never blocking.
--   4. safety: everything is pcall-guarded, P.enabled=false disables the module entirely,
--      and if the preload has not finished the original lazy path still loads the rest.
--
-- Release is unchanged: Fightsystem.clearFight -> SkillSystem:unloadSkill -> P.stop()
-- (nothing is kept across battles).
local P = {}
-- Use the original skill-loading path. A second loader must not register and
-- purge the same CCB pools while the battle is creating/playing their nodes.
P.enabled = false
P.minPerFrame = 1
P.maxPerFrame = 12
P.startPerFrame = 4
P.budget = 0.0015        -- do not *start* another entry once this many seconds were spent
P.sceneWaitFrames = 180  -- if the scene never shows up, start anyway (~3 s at 60 fps)
P.ccbiCost = 3           -- a CCB node creation is much heavier than a texture
P.log = true             -- one cclog summary per battle (device-side evidence)

local schedule
local queue
local index
local perFrame = P.startPerFrame
local waitFrames = 0
local stat = {items = 0, frames = 0, skipped = 0}

local function clock()
  return os.clock and os.clock() or 0
end

local function loadingSys()
  return LoadingSys
end

local trustModules
local function trustBusy()
  if trustModules == nil then
    trustModules = {}
    local ok, a = pcall(require, 'offline/TrustWork')
    if ok then trustModules[1] = a end
    local ok2, b = pcall(require, 'offline/TrustResources')
    if ok2 then trustModules[2] = b end
  end
  for i = 1, 2 do
    local m = trustModules[i]
    if m and m.busy and m.busy() then return true end
  end
  return false
end

local function unschedule()
  if schedule and SchedulerCom then
    pcall(function() SchedulerCom:unscheduleScriptEntry(schedule) end)
  end
  schedule = nil
end

local function release()
  local L = loadingSys()
  if L then pcall(function() L:UnLoadTeamMemberSkillRes() end) end
end

-- The battle scene is up when the fight layers exist; until then the main thread is busy
-- building the scene, so this module stays completely idle.
local function sceneReady()
  if not Fightsystem then return false end
  return Fightsystem.Layer_Card ~= nil or Fightsystem.Layer_UI ~= nil or Fightsystem.Layer_EffBkg ~= nil
end

-- own-side skills, ordered by the round/action order of the computed result
local function orderFromResult(order, seen)
  local result = nil
  if Fightsystem then result = Fightsystem.msg_cardFightResult or Fightsystem.pvpMsgResult end
  local rounds = result and result.rounds
  if type(rounds) ~= 'table' then return end
  for r = 1, #rounds do
    local actions = rounds[r] and rounds[r].actions
    if type(actions) == 'table' then
      for a = 1, #actions do
        local action = actions[a]
        local src = action and action.src
        local skill = action and action.ID
        if src and src.camp == 0 and skill and not seen[skill] then
          seen[skill] = true
          order[#order + 1] = skill
        end
      end
    end
  end
end

-- P.groups: [{skill=<id>, entries={LoadingSys entry,...}}, ...] in registration order
local function buildQueue()
  local order, seen = {}, {}
  orderFromResult(order, seen)
  queue = {}
  local used = {}
  for _, skill in ipairs(order) do
    for _, g in ipairs(P.groups or {}) do
      if g.skill == skill and not used[g] then
        used[g] = true
        for _, tbl in ipairs(g.entries) do queue[#queue + 1] = tbl end
      end
    end
  end
  -- anything our side never casts (e.g. skills the AI did not pick), then the buddy card
  for _, g in ipairs(P.groups or {}) do
    if not used[g] then
      used[g] = true
      for _, tbl in ipairs(g.entries) do queue[#queue + 1] = tbl end
    end
  end
  index = 1
end

local function step()
  if not P.enabled then P.stop() return end
  local L = loadingSys()
  if not L then P.stop() return end
  if not queue then
    if trustBusy() then return end
    waitFrames = waitFrames + 1
    if not sceneReady() and waitFrames < P.sceneWaitFrames then return end
    buildQueue()
  end
  if not index then P.stop() return end
  -- never fight over frames with a visible loading screen
  if L.bLoading and L.bLoadProgUIShow then return end
  local t0 = clock()
  local cost = 0
  stat.frames = stat.frames + 1
  while cost < perFrame and index <= #queue do
    if clock() - t0 > P.budget then break end
    local tbl = queue[index]
    index = index + 1
    if tbl and tbl.nRef and tbl.nRef > 0 and not tbl.bLoad then
      pcall(L.LoadOneRes, L, tbl)
      stat.items = stat.items + 1
    else
      stat.skipped = stat.skipped + 1
    end
    cost = cost + ((tbl and tbl.bCCBI) and P.ccbiCost or 1)
  end
  local elapsed = clock() - t0
  if elapsed <= 0.002 and cost >= perFrame then
    perFrame = math.min(P.maxPerFrame, perFrame + 1)
  elseif elapsed >= 0.005 then
    perFrame = math.max(P.minPerFrame, perFrame - 1)
  end
  if index > #queue then
    if P.log and CCLuaLog then
      CCLuaLog(string.format('v104 preload: %d entries in %d frames (skipped %d)',
        stat.items, stat.frames, stat.skipped))
    end
    unschedule()
    index = nil
    queue = nil
    P.finished = true
  end
end

function P.stop()
  local owned = P.registered
  unschedule()
  index = nil
  queue = nil
  waitFrames = 0
  perFrame = P.startPerFrame
  stat = {items = 0, frames = 0, skipped = 0}
  P.key = nil
  P.registered = nil
  P.finished = false
  P.groups = nil
  if owned then release() end
end

-- Capture exactly the entries one skill registers.  The engine's RemoveRes only drops
-- nRef to 0 and never removes the entry from tblLoadRes, so a "#tblLoadRes delta" is
-- unreliable: re-registering the same team after a fight hits those stale entries, adds
-- no new rows, and would capture nothing (that bug made the 2nd battle preload nothing).
-- Registering into a scratch list and merging it back by path is exact, and it keeps the
-- refcounts of entries shared with other owners (monsters, fight-com resources) right.
local function captureSkill(L, sid)
  local saved = L.tblLoadRes
  local scratch = {}
  L.tblLoadRes = scratch
  local ok = pcall(L.LoadSkillRes, L, sid)
  L.tblLoadRes = saved
  if not ok then return nil end
  local byPath = {}
  for i = 1, #saved do byPath[saved[i].fullPath] = saved[i] end
  local entries = {}
  for i = 1, #scratch do
    local t = scratch[i]
    local real = byPath[t.fullPath]
    if real then
      real.nRef = real.nRef + (t.nRef or 1)
      entries[#entries + 1] = real
    else
      saved[#saved + 1] = t
      byPath[t.fullPath] = t
      entries[#entries + 1] = t
    end
  end
  return entries
end

-- Registration only (cheap: appends paths, no decoding).  Loading happens in step().
function P.start(allies)
  if not P.enabled or type(allies) ~= 'table' then return end
  local L = loadingSys()
  if not L then return end
  local ids, key = {}, {}
  for i = 1, #allies do
    local unit = allies[i]
    if unit and unit.instID and unit.instID ~= INVALID_CARD_INST_ID then
      ids[#ids + 1] = unit.instID
      key[#key + 1] = tostring(unit.instID)
    end
  end
  if #ids == 0 then return end
  key = table.concat(key, ',')
  -- multi-wave: the same team is re-sent for every wave; keep what is already registered
  if P.key == key and P.registered then return end
  P.stop()
  local groups, teamIDs = {}, {}
  local ok = pcall(function()
    for i = 1, #ids do
      local card
      if CardLogic and CardLogic.GetCard then card = CardLogic:GetCard(ids[i]) end
      local hero = card and card_hero_desc and card_hero_desc[card.m_iResID] or nil
      if hero then
        local skillIDs = {hero.NormalSkillID or 0, hero.UltiSkillID or 0}
        for s = 1, 2 do
          local sid = skillIDs[s]
          if sid ~= 0 then
            local entries = captureSkill(L, sid)
            teamIDs[#teamIDs + 1] = sid
            groups[#groups + 1] = {skill = sid, entries = entries or {}}
          end
        end
      end
    end
    L.vecTeamSkillID = teamIDs
    L:LoadBuddySkillRes(true)                 -- released by clearFight via UnLoadBuddySkillRes
  end)
  if not ok then return end
  P.key = key
  P.registered = true
  P.groups = groups
  P.finished = false
  queue = nil
  index = nil
  waitFrames = 0
  stat = {items = 0, frames = 0, skipped = 0}
  if not SchedulerCom then return end
  schedule = SchedulerCom:scheduleScriptFunc(step, 0, false)
  if schedule == nil then P.groups = nil end
end

return P
