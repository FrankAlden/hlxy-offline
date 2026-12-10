-- User approved the complete proposal on 2026-09-12. These are temporary rules, not official server formulas.
-- Missing server details documented in output/符文缺失规则建议-v77.md.
-- Never enable by migration, test defaults, or unrelated feature flags.
return {version=1,confirmed=true,ordinaryGrowth='stage_linear',upclass='add_uniform_on_failure',
 learnGoldMin=1,learnGoldMax=3,learnDiamondMin=4,learnDiamondMax=6,
 firstGrowthRound=1,stackCap=12}
