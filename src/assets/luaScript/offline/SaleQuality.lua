-- Ten explicit categories: the original eight plus separate orange and
-- gold-bordered orange choices.  Sale protections are still enforced by
-- CardActions, so locked/deployed/defence cards never become candidates.
-- This module only builds selections;
-- MARKET sale, price, receipts and resource commits remain in CardActions.
local Q={order={'white','green','goldGreen','blue','goldBlue','peach','purple','goldPurple','orange','goldOrange'},labels={['white']='白卡',['green']='绿卡',['goldGreen']='金边绿卡',['blue']='蓝卡',['goldBlue']='金边蓝卡',['peach']='桃子',['purple']='紫卡',['goldPurple']='金边紫卡',['orange']='橙卡',['goldOrange']='金边橙卡'}}
local A=require('offline/CardActions')
local K=require('offline/CardKinds')
function Q.classify(h)
 if type(h)~='table'then return nil,'缺少卡牌配置'end
 if h.HasGoldenBox~=0 and h.HasGoldenBox~=1 then return nil,'金边配置无效'end
 -- v76：桃子=经验卡(CardKinds.types.Exp)。必须在星级判断之前：三千年蟠桃是3★、六千年蟠桃是4★
 if h.Type==K.types.Exp then return 'peach' end
 if h.Star==1 or h.Star==2 then return 'white' end
 if h.Star==3 then return h.HasGoldenBox==1 and 'goldGreen'or'green'end
 if h.Star==4 then return h.HasGoldenBox==1 and 'goldBlue'or'blue'end
 -- 5★ = 紫卡 / 金边紫卡；6★ 及以上单列为橙卡 / 金边橙卡。
 if h.Star==5 then return h.HasGoldenBox==1 and'goldPurple'or'purple'end
 if h.Star>=6 then return h.HasGoldenBox==1 and'goldOrange'or'orange'end
 return nil,'不属于筛选品质'
end
function Q.scan(O,choice)
 choice=choice or{};for k,v in pairs(choice)do assert(Q.labels[k]and type(v)=='boolean','品质筛选条件无效')end
 local result={list={},ids={},review={},counts={},count=0,gold=0,examined=0};local ctx=A.saleContext(O)
 for _,k in ipairs(Q.order)do result.counts[k]=0 end
 -- One bag traversal; warehouse never contributes candidates. The operation's
 -- indexed guard context is private and discarded after this synchronous scan.
 for _,c in ipairs(O.state.cards)do
  result.examined=result.examined+1
  local kind=Q.classify(card_hero_desc[c.resID])
  if kind and A.eligible(O,c.instID,nil,ctx)then
   local ok,price=pcall(A.price,c)
   if ok then
    result.counts[kind]=result.counts[kind]+1
    if choice[kind]then
     assert(not result.ids[c.instID],'背包中存在重复实例')
     result.review[c.instID]={resID=c.resID,level=c.level,price=price}
     result.ids[c.instID]=true;result.list[#result.list+1]={instid=c.instID,resid=c.resID}
     result.count=result.count+1;result.gold=result.gold+price
    end
   end
  end
 end
 return result
end
function Q.apply(O,sell,choice)
 local result=Q.scan(O,choice) -- Build completely before replacing the draft.
 sell.selheroinstidlist=result.list;sell.SelCount=result.count;sell.totalprice=result.gold
 sell.saleQualityReview=result.review
 sell.isFiltered=true;sell:updateListCells() -- One visible-list/info update.
 return result
end
function Q.validateSelection(O,sell)
 local ctx=A.saleContext(O);local seen={}
 for _,v in ipairs(sell.selheroinstidlist)do
  assert(not seen[v.instid],'出售清单实例重复');seen[v.instid]=true
  local c=A.requireCard(O,v.instid,nil,ctx);local price=A.price(c)
  local review=sell.saleQualityReview and sell.saleQualityReview[v.instid]
  assert(not review or(review.resID==c.resID and review.level==c.level and review.price==price),'卡牌状态或售价已改变，请重新选择并确认')
 end
end
function Q.confirmRows(selected)
 -- Original confirm CCTableView, one actual instance per cell: its existing
 -- cancel callback can now remove an individual duplicate, rather than a stack.
 local entries,seen={},{}
 for _,v in ipairs(selected)do
  assert(not seen[v.instid],'出售清单实例重复');seen[v.instid]=true
  local c=CardLogic:GetCard(v.instid)
  if c then entries[#entries+1]={instid=v.instid,resid=c.m_iResID}end
 end
 local old=CardSortSystem.SortType;CardSortSystem.SortType=CardSortType.SELL_CONFIRM
 local ok,why=pcall(table.sort,entries,function(a,b)return CardSortSystem:CompareCard(a,b)end)
 CardSortSystem.SortType=old;assert(ok,why)
 local rows={}
 for _,v in ipairs(entries)do local c=CardLogic:GetCard(v.instid)
  rows[#rows+1]={resid=c.m_iResID,level=c.m_uLevel,num=1,instids={v.instid}}
 end
 return rows
end
return Q
