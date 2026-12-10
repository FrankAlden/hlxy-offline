-- UnlimitedRules: v66 每日次数上限政策，前后端共用同一处规则。
-- 只放宽"每日次数上限"。消耗、奖励、概率、掉落、资格、前置条件、历史记录与
-- 唯一性判定一律保持原样；不新增任何资源、不清零任何记录。
--
-- 作用域（严格限定）：
--   困难副本            PworldType=2，原 PlayLimit=3
--   蟠桃园              MissionName 前缀 '蟠桃园-'，原 PlayLimit=2
--   普通难度副本        PworldType=1，原数据 214 关全部 PlayLimit=-1（本身就是不限）
--   天宫商店(藏宝阁)刷新 原上限取 card_counter[COUNTER_EXSHOP_HAVOC_REFRESH].Limit=10
--   英雄抽卡(普通招募)   原上限为客户端常量 SHOP_MAX_REFRESH_TIMES=50
--
-- 明确不涉及（保持原样）：
--   造化仙境(FeatureID 4-9)、千层塔(PworldType 5/6)、其他活动副本(PworldType 3 非蟠桃园)
--
-- v83（用户授权）新增两项：
--   符文宝箱(抽符文)每日付费次数   原值 RuneRecruitRules.paidDailyLimit=50
--   符文商店(原作营地商店)手动刷新  原版**没有**此功能（客户端隐藏按钮、后端 assert 拒绝），
--                                  本版开放：50 钻石/次补货，每日上限由本政策给出
local U = {version = 1}

-- 目标"次数上限"。普通副本原值 -1 表示不限，保持 -1 不改写成有限值，避免把"不限"降级。
U.cap = 9999

-- 每个子系统一个开关，便于审计与回归对照：关闭时行为与原始数据完全一致。
U.enabled = {
  missionAttempts = true,   -- 困难副本 / 蟠桃园 挑战与扫荡次数
  skyRefresh = true,        -- 天宫商店(藏宝阁)刷新次数
  recruit = true,           -- 英雄抽卡(普通招募 单抽/十连)每日次数
  runeDraw = true,           -- v83 符文宝箱(抽符文)每日付费次数
  runeShopRefresh = true,     -- v83 符文商店每日手动刷新次数
}

require('restable/card_pworld_desc')

local PANTAO_PREFIX = '蟠桃园-'

-- 与客户端 CommonFunc:GetPworldType 同一套分类：1=普通 2=困难 3=活动 5=千层塔普通 6=千层塔精英
function U.pworldType(id)
  return math.floor(id / 100000) % 10
end

-- 造化仙境：FeatureID 4-9。任何情况下都不在本次放开范围内。
function U.isFairyland(d)
  return d ~= nil and d.FeatureID ~= nil and d.FeatureID >= 4 and d.FeatureID <= 9
end

-- 是否为本次放开的目标关卡。按关卡号独立判定，因此不会波及其他活动副本。
function U.isTargetMission(id)
  local d = card_pworld_desc[id]
  if type(d) ~= 'table' then return false end
  if U.isFairyland(d) then return false end
  local t = U.pworldType(id)
  if t == 1 or t == 2 then return true end
  local name = d.MissionName
  return type(name) == 'string' and name:find(PANTAO_PREFIX, 1, true) == 1
end

-- 关卡的"有效每日上限"。
--   nil      : 关卡不存在，交回调用方按原逻辑 assert
--   -1       : 原本就不限（普通副本 214 关即为此类），保持不变
--   有限原值  : 目标关卡提升为 U.cap，其余关卡原样返回
function U.missionLimit(id)
  local d = card_pworld_desc[id]
  if type(d) ~= 'table' then return nil end
  local limit = d.PlayLimit
  if limit == nil or limit < 0 then return limit end
  if U.enabled.missionAttempts and U.isTargetMission(id) then return U.pworldType(id)==2 and 10 or U.cap end
  return limit
end

-- 天宫商店(藏宝阁)每日刷新上限。original 为 card_counter 里的原值。
function U.skyRefreshLimit(original)
  if not U.enabled.skyRefresh then return original end
  if original ~= nil and original >= U.cap then return original end
  return U.cap
end

-- 英雄抽卡(普通招募)每日次数上限。original 为客户端原常量。
function U.recruitDailyLimit(original)
  if not U.enabled.recruit then return original end
  if original ~= nil and original >= U.cap then return original end
  return U.cap
end

-- 符文宝箱(抽符文)每日付费次数上限。original 为 RuneRecruitRules 里的原值。
function U.runeDrawDailyLimit(original)
  if not U.enabled.runeDraw then return original end
  if original ~= nil and original >= U.cap then return original end
  return U.cap
end

-- 符文商店每日手动刷新次数上限。原版无此功能，original 传 0。
function U.runeShopRefreshLimit(original)
  if not U.enabled.runeShopRefresh then return original or 0 end
  if original ~= nil and original >= U.cap then return original end
  return U.cap
end

return U
