local M={}
local Economy=require('offline/FeatureEconomy')
local Tasks=require('offline/Tasks')

local function sources(O)
 local state=O.state
 return {state.journey and state.journey.mail or {},state.realmRaid and state.realmRaid.mail or {}}
end

function M.list(O)
 require('offline/RealmRaid').refresh(O)
 local p=card_cs_pb
 local mails={}
 for _,list in ipairs(sources(O))do
  for _,mail in ipairs(list)do mails[#mails+1]=mail end
 end
 if #mails>0 then
  O.emit(O.response(p.MAIL,'mail',{cmd=p.MAIL_LIST_SYS,mailList=mails}))
 end
end

function M.execute(O,q)
 local p=card_cs_pb
 if q.cmd==p.MAIL_LIST_SYS then M.list(O);return end
 if q.srcType~=p.MAIL_SRC_SYS then return end
 local index,mail,source,raid
 for kind,list in ipairs(sources(O))do
  for i,entry in ipairs(list)do
   if q.idx==entry.idx then index,mail,source,raid=i,entry,list,kind==2;break end
  end
  if mail then break end
 end
 if not mail then return end
 local reply={cmd=q.cmd,idx=mail.idx,srcType=mail.srcType}
 local now=Tasks.now(O)
 local messages={}
 if q.cmd==p.MAIL_READ then
  mail.readTime=mail.readTime>0 and mail.readTime or now
  local content=raid and '请查收本次三界讨伐奖励。' or '你已通过四难。请查收本周首通奖励。'
  reply.MailFull={base=mail,content=content}
 elseif q.cmd==p.MAIL_FETCH then
  local items={}
  local diamonds,gold=0,0
  if mail.fetchTime==0 then
   for _,item in ipairs(mail.acclist)do
    if item.type==p.MAIL_ACC_TB then
     Economy.money(O.state,'tb',item.Num);diamonds=diamonds+item.Num
    elseif item.type==p.MAIL_ACC_BY then
     Economy.money(O.state,'by',item.Num);gold=gold+item.Num
    else
     Economy.score(O.state,item.accID,item.Num)
     local total=O.state.scores[tostring(item.accID)]
     items[#items+1]={type=2,id=item.accID,value=item.Num}
     messages[#messages+1]=O.response(p.SCORE_CHG,'cardChg',{scoreID=item.accID,scoreValue=total})
    end
   end
   for _,msg in ipairs(O.propertyMessages(O.state.role))do messages[#messages+1]=msg end
   mail.fetchTime=now
  end
  reply.mailList={mail}
  reply.fetchResult={tb=diamonds,by=gold,items=items}
 elseif q.cmd==p.MAIL_DEL then
  assert(mail.fetchTime>0,'请先领取邮件附件')
  table.remove(source,index)
 else return end
 local ack=O.response(p.MAIL,'mail',reply)
 O.save()
 for _,msg in ipairs(messages)do O.emit(msg)end
 O.emit(ack)
end

return M
