-- Original TeamObject:updateBp body; only dependencies injected. No invented scoring.
return function(self,bIsOnlyCardBaseBp,providers)
  local CardLogic,CommonFunc,TrumpLogic,EquipModel,RuneLogic,PracticeLayer,JinshenLogic,card_bp = providers.CardLogic,providers.CommonFunc,providers.TrumpLogic,providers.EquipModel,providers.RuneLogic,providers.PracticeLayer,providers.JinshenLogic,providers.card_bp
  local function calMemberBp(instid)
    local teamCard = CardLogic:GetCard(instid)
    
    if teamCard and teamCard.pHeroDesc then
      local iAtk = teamCard:GetAtk(bIsOnlyCardBaseBp)
      local iHp = teamCard:GetHp(bIsOnlyCardBaseBp)
      local fCardAttrBp = iHp + 3.2 * iAtk
      local iSkillRank = math.mod(teamCard.pHeroDesc.UltiSkillID, 10)
      local fSkillMod = 6.65
      if iSkillRank ~= 0 then
        fSkillMod = 5.55
      end
      local fMustSkillRate = (teamCard.m_chUltiSkillLevel + 8.83) / fSkillMod
      local equipBp = 0
      local trumpBp = 0
      local iRuneBp = 0
      if not bIsOnlyCardBaseBp then
        trumpBp = TrumpLogic.GetExclusiveTrumpBp(instid)
        local bIsMainCard = CommonFunc:IsMainCard(teamCard.m_iResID)
        if bIsMainCard then
          equipBp = EquipModel:GetEquipBpByInstId(instid)
          iRuneBp = RuneLogic:getGainBpByCard(teamCard.m_iResID)
        end
      end
      local iAllBp = math.floor(fCardAttrBp * fMustSkillRate / 30) + teamCard.m_uLevel * teamCard.pHeroDesc.BpRate / 1000
      return iAllBp + equipBp + trumpBp + iRuneBp
    end
    return 0
  end
  
  local function calLeaderSkillBp()
    local pLeaderObj = self:GetLeaderCard()
    if pLeaderObj == nil then
      return 0
    end
    if pLeaderObj.m_iStudyLeaderSkillID == 0 then
      return 0
    end
    local iSkillRank = math.mod(pLeaderObj.m_iStudyLeaderSkillID, 10)
    if pLeaderObj.m_iStudyLeaderSkillID == 13999991 then
      iSkillRank = 5
    end
    local iSkillNum = 0
    for i = 1, #self.teammemberList do
      local instid = self.teammemberList[i]
      local teamCard = CardLogic:GetCard(instid)
      if teamCard ~= nil then
        if require('offline/PowerFieldPolicy').uiMatches(teamCard,pLeaderObj.m_iStudyLeaderSkillID)then iSkillNum=iSkillNum+1 end
      end
    end
    iSkillNum=math.min(iSkillNum,5)
    for k, v in ipairs(card_bp) do
      if v.SkillRank == iSkillRank and iSkillNum == v.Num then
        return v.Bp
      end
    end
    return 0
  end
  
  local iTeamBP = 0
  if not bIsOnlyCardBaseBp then
    iTeamBP = calLeaderSkillBp()
  end
  for i = 1, #self.teammemberList do
    local instid = self.teammemberList[i]
    iTeamBP = iTeamBP + calMemberBp(instid)
  end
  if 0 < iTeamBP and not bIsOnlyCardBaseBp then
    iTeamBP = iTeamBP + PracticeLayer.getCurPracBp()
    iTeamBP = iTeamBP + JinshenLogic:getBpByJinshen()
  end
  self.teambp = math.floor(iTeamBP)
end
