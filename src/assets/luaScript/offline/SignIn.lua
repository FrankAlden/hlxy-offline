local S={};local T=require('offline/Tasks');local E=require('offline/FeatureEconomy')
require('restable/card_signin_desc');require('restable/card_signin_acc_desc')
function S.ensure(O)
 local now=T.now(O);local d=os.date('!*t',now+28800);local month=d.year*100+d.month
 local v=O.state.signinLocal
 if not v or month>v.month then v={month=month,lastDay=0,signinNum=0,patchNum=0,accAwardFlag=0};O.state.signinLocal=v;O.save()end
 return v,d
end
function S.info(O)
 local v,d=S.ensure(O)
 return {isSignined=v.lastDay==d.day and 1 or 0,signinNum=v.signinNum,patchNum=v.patchNum,accAwardFlag=v.accAwardFlag}
end
local function grant(O,item,mul)
 local n=item.Num*mul
 if item.Type==1 then E.card(O,item.ID,n)
 elseif item.Type==2 then E.score(O.state,item.ID,n)
 elseif item.Type==3 then E.money(O.state,'tb',n)
 elseif item.Type==4 then E.money(O.state,'by',n)
 elseif item.Type==5 then
  require('restable/card_vip_desc');local r=O.state.role
  require('offline/DiamondBalance').check(r.accuTb+n);r.accuTb=r.accuTb+n
  for lv,row in pairs(card_vip_desc)do if row.Tb<=r.accuTb then r.vipLevel=math.max(r.vipLevel,lv)end end
 else error('签到奖励类型尚未支持：'..item.Type)end
end
function S.execute(O,req)
 E.run(O,req,function()
  local p=card_cs_pb;local q=req.msg2s.signin;local v,d=S.ensure(O);local count=v.signinNum+v.patchNum
  if q.cmd==p.SIGNIN_SIGNIN or q.cmd==p.SIGNIN_PATCH then
   if q.cmd==p.SIGNIN_SIGNIN then assert(v.lastDay<d.day,'今天已经签到或设备日期回退');assert(count<d.day,'当天签到数量已满');v.lastDay=d.day;v.signinNum=v.signinNum+1
   else assert(count<d.day-(v.lastDay==d.day and 0 or 1),'没有漏签日期');E.money(O.state,'tb',-(v.patchNum+1)*50);v.patchNum=v.patchNum+1 end
   local row=assert(card_signin_desc[d.month*100+count+1],'签到奖励不存在')
   grant(O,row.Item,O.state.role.vipLevel>=row.Vip and 2 or 1)
  elseif q.cmd==p.SIGNIN_ACC_AWARD then
   local index=({[5]=1,[10]=2,[15]=3,[20]=4,[25]=5,[30]=6})[q.accDays];assert(index,'累计签到档位不存在')
   local total=0;for _,row in pairs(card_signin_desc)do if row.Month==d.month then total=total+1 end end
   local need=index==6 and total or q.accDays;assert(count>=need,'累计签到次数不足')
   local bit=2^(index-1);assert(math.floor(v.accAwardFlag/bit)%2==0,'累计奖励已领取')
   local row=assert(card_signin_acc_desc[d.month*100+q.accDays]);local mul=row.Vip>0 and O.state.role.vipLevel>=row.Vip and 2 or 1
   for _,it in ipairs(row.Items)do grant(O,it,mul)end
   v.accAwardFlag=v.accAwardFlag+bit
  else error('签到操作无效')end
  local data=S.info(O);data.cmd=q.cmd
  return {type=p.SIGNIN,field='signin',payload=data}
 end)
end
return S
