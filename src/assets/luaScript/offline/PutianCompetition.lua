-- Isolated registration snapshots and rewards for the local 普天同庆 mode.
local P = {}
local Rules = require('offline/PutianRules')
local Tasks = require('offline/Tasks')
local Work = require('offline/TrustWork')

local function clone(value)
  return Tasks.clone(value)
end

function P.teamPower(state, team)
  return Rules.snapshot(state, {leaderInstID=team.leader, members=team.members}).bp
end

local function snapshots(state, teams)
  local result, total = {}, 0
  for index=1,3 do
    local team = assert(teams[index], '请先设置三套阵容')
    result[index] = Rules.snapshot(state, {leaderInstID=team.leader, members=team.members})
    total = total + result[index].bp
  end
  return result, total
end

function P.freeze(O, mode)
  mode.putianRankReceipt = nil
  mode.putianPlacement = nil
  mode.registrationTeams = nil
  mode.registrationSnapshots = nil
  if not mode.bracket.spectator then
    local teams = require('offline/LocalWar').challengeTeams(O, mode)
    require('offline/LocalWar').validateChallengeTeams(O, teams, true)
    mode.registrationTeams = clone(teams)
    local total
    mode.registrationSnapshots, total = snapshots(O.state, teams)
    mode.bracket.entrants['0'].power = total
  end
  -- NPC data is deterministic and frozen per registration, as player data is.
  for id, entrant in pairs(mode.bracket.entrants) do
    if id ~= '0' then
      local state = require('offline/MaxBot').state(O)
      local used, teams, cards = {}, {}, {}
      for index=1,3 do
        local pool = {}
        for _, card in ipairs(state.cards) do
          if require('offline/LocalArena').botEligible(card) and not used[card.resID%1000] then
            pool[#pool+1] = card
          end
        end
        table.sort(pool, function(a,b) return a.instID < b.instID end)
        local lineup = require('offline/ArenaBotTeams').build(pool, entrant.seed+index, (tonumber(id)+index*7-2)%30+1)
        teams[index] = {members=clone(lineup.members), leader=lineup.leader}
        for _, card in ipairs(lineup.cards) do
          cards[#cards+1] = card
          used[card.resID%1000] = true
        end
      end
      entrant.snapshots, entrant.power = snapshots({cards=cards}, teams)
      Work.check('putian-registration', true)
    end
  end
end

function P.bot(O, mode, id)
  local entrant = assert(mode.bracket.entrants[tostring(id)], '参赛者不存在')
  assert(entrant.snapshots and #entrant.snapshots==3, '普天同庆报名快照缺失')
  local teams, opponents = {}, {}
  for index, snapshot in ipairs(entrant.snapshots) do
    local members = {}
    for _, entry in ipairs(snapshot.formation) do members[#members+1] = clone(entry.member) end
    teams[index] = {leader=snapshot.leader, members=members}
    opponents[index] = {putian=true, snapshot=snapshot, teamPower=snapshot.bp}
  end
  return {owner={putianSnapshots=entrant.snapshots}, teams=teams, opponents=opponents, power=entrant.power}
end

function P.player(O, mode)
  local id = assert(require('offline/ChallengeBracket').opponentID(mode), '本轮没有自己的对战')
  local bot = P.bot(O, mode, id)
  local own = assert(mode.registrationSnapshots, '请先报名')
  local ownPower = mode.bracket.entrants['0'].power
  local opponents = clone(bot.opponents)
  for index, opponent in ipairs(opponents) do
    opponent.selfSnapshot = own[index]
    opponent.firstCamp = P.firstCamp(ownPower, bot.power, own[index].bp, opponent.snapshot.bp, index, mode.seed+index)
  end
  return opponents, mode.bracket.entrants[tostring(id)].name, id
end

function P.firstCamp(leftPower, rightPower, leftTeamPower, rightTeamPower, index, seed)
  if leftPower ~= rightPower then
    local leftStarts = (leftPower > rightPower) == (index ~= 2)
    return leftStarts and 0 or 1
  end
  if leftTeamPower ~= rightTeamPower then return leftTeamPower > rightTeamPower and 0 or 1 end
  return (seed*48271%2147483647)%2
end

function P.placement(mode, record, stage)
  if not record.won then mode.putianPlacement = ({1,2,4,8,12})[stage]
  elseif mode.champion then mode.putianPlacement = 16 end
end

function P.settle(O, mode)
  if not mode.ended or mode.bracket.spectator or mode.putianRankReceipt then return end
  local quantity = assert(mode.putianPlacement, '本届名次尚未确定')
  require('offline/FeatureEconomy').score(O.state, Rules.item, quantity)
  local award = {kind='score', id=Rules.item, num=quantity}
  mode.putianRankReceipt = {round=mode.round, award=clone(award)}
  return award
end

return P
