-- Page-owned, weak-key node cache; no account snapshots or recurring work.
local V={};local cache=setmetatable({},{__mode='k'})
-- v111: the single damage formatter used by all three world-boss displays.
-- 亿/万 with one decimal keeps the magnitude readable; exact integers below 10000 stay as
-- they are; nil renders as an em dash so an unknown field never shows the literal "nil".
function V.FormatHurt(n)
 if type(n)~='number'or n~=n then return '—'end
 if n>=100000000 then return string.format('%.1f亿',n/100000000)end
 if n>=10000 then return string.format('%.1f万',n/10000)end
 return string.format('%d',n)
end
function V.text(n,s)if n then n:setString(s)end end
function V.visible(n,b)if n then n:setVisible(b)end end
function V.same(n,key)return cache[n]==key end
function V.mark(n,key)cache[n]=key end
function V.clear()cache=setmetatable({},{__mode='k'})end
function V.slot(node,key,make)
 if not node or V.same(node,key)then return end
 node:removeAllChildrenWithCleanup(true);local n=make()
 if n then node:addChild(n,1,110);V.mark(node,key)end
end
function V.summary(id)
 local W=require('offline/WorldBoss');local r=W.record(Offline.state,id)
 if not r then return '首次挑战免费；累计伤害达到档位可获得奖励。'end
 local a,tier=W.awards(id,r.damage,r.hp==0)
 -- v112: the popup already shows 本场伤害 in the CCBI big number (池 #56 + totalHurt) and the
 -- boss panel shows 本期累计伤害 / 历史最高伤害 in its native slots, so one merged line is
 -- enough here; the 29-char sentence that used to be the first line is gone (it was drawn
 -- across the popup ribbon and cut off on the boss panel). V.summary keeps its name because
 -- worldboss_logic.lua:164 passes it straight into messagebox:create1.
 local text={}
 if r.paid then text[#text+1]='奖励已全部到账'end
 text[#text+1]='本轮累计：'..V.FormatHurt(r.damage)..'，历史最高：'..V.FormatHurt(r.best)
 if a.by>0 then text[#text+1]='金币 ×'..a.by end
 for _,v in ipairs(a.jifen.jifenIDs)do text[#text+1]=require('offline/ActivityRewards').name(v.scoreID)..' ×'..v.value end
 if tier==0 and r.hp>0 then text[#text+1]='尚未达到伤害奖励档位'end
 return table.concat(text,'\n')
end
-- v112: the single line shown in the boss-panel blue block (本场伤害 of the last fight).
function V.lastLine(id)
 local W=require('offline/WorldBoss');local r=W.record(Offline.state,id)
 if not r then return '本场伤害：—'end
 return '本场伤害：'..V.FormatHurt(r.lastHurt)
end
function V.summaryNode(node,id)
 if not node then return end
 -- v112: the boss panel already shows 本期累计伤害 / 历史最高伤害 in its native slots
 -- (rankName+rankHurt, 池 #89+lblBestHurt) and drops 掉落/挑战次数 next to them, so this
 -- blue block keeps only the one figure with no native home: 本场伤害. One line <=12 chars
 -- fits the 315-wide panel (start x=243 -> about 309 px usable) instead of the old
 -- 551-wide 29-char block whose right half fell off the 640-wide screen.
 local text=V.lastLine(id)
 if V.same(node,text)then return end
 local label=node:getChildByTag(110)
 if not label then
  node:removeAllChildrenWithCleanup(true)
  local panel=CCLayerColor:create(ccc4(62,116,177,255));panel:setContentSize(CCSizeMake(315,277));panel:setPosition(237,120);node:addChild(panel,0,111)
  label=CCLabelTTF:create(text,'Arial',19);label:setFontSize(19);label:setAnchorPoint(ccp(0,1));label:setPosition(243,390);node:addChild(label,1,110)
 else label:setString(text)end
 V.mark(node,text)
end
-- v112: one line for the popup. The CCBI big number above already carries 本场伤害, so this
-- line only merges 本期累计 / 历史最高 and no longer repeats 本场 (fits inside the 640-wide
-- popup: 16 chars * 20px = 320 <= 640).
function V.curLine(id)
 local W=require('offline/WorldBoss');local r=W.record(Offline.state,id)
 if not r then return '首次挑战免费；累计伤害达到档位可获得奖励。'end
 return '本轮累计：'..V.FormatHurt(r.damage)..'，历史最高：'..V.FormatHurt(r.best)
end
-- v112: the reward list stays its own label so it can be laid out below the CCBI 提示 line.
function V.awardsText(id)
 local W=require('offline/WorldBoss');local r=W.record(Offline.state,id)
 if not r then return ''end
 local a,tier=W.awards(id,r.damage,r.hp==0)
 local text={}
 if a.by>0 then text[#text+1]='金币 ×'..a.by end
 for _,v in ipairs(a.jifen.jifenIDs)do text[#text+1]=require('offline/ActivityRewards').name(v.scoreID)..' ×'..v.value end
 if tier==0 and r.hp>0 then text[#text+1]='尚未达到伤害奖励档位'end
 return table.concat(text,'\n')
end
-- v112: the old single label was centred on g_WinSize.height*0.32, which is exactly the CCBI
-- ribbon band, so the text was drawn across it. Two labels with anchor (0.5,1) grow downwards:
-- the merged line sits in the only empty band (measured design y 449-530 -> top 490) and the
-- reward list starts below the CCBI 提示 line (347-374) at its v111 place (345).
function V.result(node,id)
 local line=CCLabelTTF:create(V.curLine(id),'Arial',20)
 line:setFontSize(20);line:setAnchorPoint(ccp(0.5,1));line:setPosition(g_WinSize.width/2,490);node:addChild(line,10,110)
 local awards=CCLabelTTF:create(V.awardsText(id),'Arial',20)
 awards:setFontSize(20);awards:setAnchorPoint(ccp(0.5,1));awards:setPosition(g_WinSize.width/2,345);node:addChild(awards,10,111)
end
function V.description(weak)
 local W=require('offline/WorldBoss');local id=weak and 41304301 or 41304101
 local thresholds=weak and{84000,250000,500000,1000000,1400000,1700000}or{250000,700000,1400000,2700000,5400000,11000000}
 local t={'<font color=0xffffff size=22>世界领主：60级开放，全天可挑战，不限次数。新一轮领主总生命10亿。青龙、朱雀法抗提高50个百分点；玄武、白虎物抗提高50个百分点。<br>每轮首次挑战免费，之后每次续战选择50000金币或20钻石。续战可重新布阵，领主保留生命。无体力消耗。<br>击杀领主或主动结束本轮时，按本轮累计伤害最高达成档结算一次，不叠加各档。普通返回、退出游戏或时间变化不会结束本轮。已结算后点击开始挑战，可确认开启新一轮；历史最高伤害保留。击杀额外获得破军战戟碎片10、逆鳞战戟碎片10。<br>伤害奖励：'}
 W.catalog()
 for _,n in ipairs(thresholds)do
  local a=W.awards(id,n,false);local text={'<br>'..n..'伤害：金币'..a.by}
  for _,v in ipairs(a.jifen.jifenIDs)do text[#text+1]=require('offline/ActivityRewards').name(v.scoreID)..'×'..v.value end
  t[#t+1]=table.concat(text,'，')
 end
 t[#t+1]='</font>';return table.concat(t)
end
return V

