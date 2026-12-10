-- v89: 用户授权的**补充**合成白名单（只针对原包 IsCanCompose=0 的角色系「金帛卷」）。
-- 原包设定：同系列「低阶 5 本 → 高阶 1 本」逐阶往上合成，是否开放由 card_scoredesc.IsCanCompose 决定，
-- 目标书按 bookID+1 约定（全 126 条经书都满足 id+1 即下一档、Color+1）。
-- 但 30 本角色系金帛卷里原包只给 4 本（6720心经/6721大般若经/6722大藏经/6724六字大明咒）开了开关，
-- 另外 26 本同为金帛卷却不能合成 —— 用户认定为 bug，授权补开这 26 本（仍按原规则：5 换 1，目标 = id+1）。
-- 明确**不**包含：橙阶舍利卷（没有更高档）、佛尘/舍利子（材料）、无字真经（兑换凭证）、
-- 6730龙王经的绿蓝档；hot145单机适配补齐6726迦楼罗经和6727修心利刃轮绿蓝档。
-- 规则只放在 offline 层，**原包 card_scoredesc 一个字节都不改**；后端 Fofa.execute 的 COMPOSE 分支与
-- 客户端 fofa_book_detail 的按钮可见性统一读这一处，避免"看得见点不了/看不见点得了"。
-- 性能：require 时构建一次白名单表，之后每本书 O(1)；合成本身是两次 s.scores 计数加减，无循环、无历史记录。
local R={version=1,confirmed=true,source='user_authorized_v89',ratio=5}
local allowed={67010005,67020005,67030005,67040005,67050005,67060005,67070005,67080005,67090005,67100005,67110005,67120005,67130005,67140005,67150005,67160005,67170005,67180005,67190005,67230005,67250005,67260005,67270005,67280005,67290005,67300005}
for _,id in ipairs({67260003,67260004,67270003,67270004})do allowed[#allowed+1]=id end
local index={}
for _,id in ipairs(allowed)do
  assert(not index[id],'授权合成白名单重复')
  index[id]=true
end
function R.allows(id)return index[id]==true end
function R.target(id)return id+1 end
function R.list()return allowed end
return R
