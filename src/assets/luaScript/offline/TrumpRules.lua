-- Extracted from the original exclusive evolution UI; no invented exceptions.
local R={godCards={
  [3090] = true,
  [4060] = true,
  [1300] = true,
  [1400] = true,
  [1500] = true,
  [4120] = true,
  [4140] = true,
  [2130] = true,
  [3130] = true,
  [4160] = true,
  [2140] = true
},commonMaxMultiplier=2,commonTableMax=500,
  -- Authorized policy: 法宝特殊兑换（如来精华按月份）每月不限次数、不保留上限。
  -- 后端不再按每月量拒绝；已兑数量继续作为真实统计（不清零、不截断、不伪造）。
  -- 客户端显示与输入上限也读取此开关，保证前后端一致，避免 current>max 出现负剩余。
  rulaiExchangeUnlimited=true}
return R
