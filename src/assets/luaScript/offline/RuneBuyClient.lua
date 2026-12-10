local C={};local active
function C.begin(panel,cmd)
 if active then return false end
 local q=card_cs_pb.CltPkgBody();q.msg2s.type=card_cs_pb.RUNE;q.msg2s.rune.cmd=cmd
 local a={panel=panel,layer=panel.l_layer,one=panel.UI.btnBuyOne,ten=panel.UI.btnBuyTen,req=q};active=a
 panel.disableBuyBtn()
 local ok,result=pcall(NetEngine.SendMsgToSvr,NetEngine,q)
 if not ok or result==false then C.failure(q);if not ok then error(result)end;return false end
 return true
end
local function finish(a)
 if a.panel.l_layer==a.layer and a.panel.UI.btnBuyOne==a.one and a.panel.UI.btnBuyTen==a.ten then a.panel.enableBuyBtn()end
end
function C.failure(q)
 local a=active;if not a or q and a.req~=q then return end
 active=nil;finish(a)
end
function C.failedReply(msg)
 local a=active;if not a then return end
 local E=require('offline/FeatureEconomy');local m=E.metadata(msg);local b=E.binding(a.req)
 if m and m.kind=='reply'and b and m.serial==b.serial then C.failure(a.req)end
end
function C.accept(msg)
 local a=active
 if not require('offline/FeatureEconomy').accept(msg,'RuneBuyLogic')then return false end
 if msg.eno~=0 then C.failure();return false end
 if a then active=nil;finish(a)end
 -- Committed data still synchronizes after the origin page is closed; do not
 -- reopen an unrelated/new page to play an old result.
 return true,not a or a.panel.l_layer==a.layer and a.panel.UI.btnBuyOne==a.one
end
return C
