-- No timers, retained pages or saved account copies. Only reset live controls.
local C={}
function C.failure()
 if PracticeSystem then PracticeSystem.PracState=nil;PracticeSystem.upgradeTimes=0 end
 for _,r in ipairs({{PracticeLayer,'btnUpGrade'},{PracticeLayer,'btnUpGrade10'},
  {PracticeBuyLayer,'btnBuy'},{BatchBuyPracticeLayer,'btnOk'}})do
  local b=r[1]and r[1][r[2]];if b then b:stopAllActions();b:setEnabled(true)end
 end
end
function C.accept(msg)
 return require('offline/FeatureEconomy').accept(msg,'PracticeSystem.recvMsg_PracticeInfo')
end
return C
