-- Generated from the original ItemComm icon mapper; build verifies exact parity.
require('common/ItemComm')
local R={}
function R.resolve(iIconID)
  local itemParam = {}
  if iIconID == 10000006 then
    iIconID = card_cs_pb.FRACTION_REPLACER_ID
  end
  local iconType = math.floor(iIconID / 10000000)
  if IconType.Common == iconType then
    if iIconID == 10000001 then
      itemParam.Type = ItemType.TB
    elseif iIconID == 10000002 then
      itemParam.Type = ItemType.BY
    elseif iIconID == 10000003 then
      itemParam.Type = ItemType.AP
    elseif iIconID == 10000007 then
      itemParam.Type = ItemType.WEEKVIP
    elseif iIconID == 10000008 then
      itemParam.Type = ItemType.MONTHVIP
    elseif iIconID == 10000009 then
      itemParam.Type = ItemType.POINTS_TYPE
      itemParam.ResID = card_cs_pb.POINTS_PRACTICE
    elseif iIconID == 10000010 then
      itemParam.Type = ItemType.POINTS_TYPE
      itemParam.ResID = card_cs_pb.POINTS_GUILDFIGHT
    elseif iIconID == 10000011 then
      itemParam.Type = ItemType.POINTS_TYPE
      itemParam.ResID = card_cs_pb.POINTS_NIMBUS
    end
  elseif IconType.CardHead == iconType then
    itemParam.Type = ItemType.CARD
    itemParam.ResID = iIconID
  elseif IconType.Score == iconType then
    itemParam.Type = ItemType.SCORE
    itemParam.ResID = iIconID
  end
  return itemParam
end
return R
