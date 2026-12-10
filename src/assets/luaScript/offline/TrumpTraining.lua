-- Original common/exclusive cultivation and resource conversion, extended in
-- v28 with configured disassembly. No granted/free materials or levels.
local R={minimumPlayerLevel=60}
local Rules=require('offline/TrumpRules')
local E=require('offline/FeatureEconomy');local F=require('offline/Fofa');local T=require('offline/Tasks')
local function requireOpen(O)assert(O.state.role.level>=R.minimumPlayerLevel,'法宝在玩家60级开放')end
local function setLevel(s,id,level)
  s.Trump=s.Trump or {list={}}
  for _,v in ipairs(s.Trump.list)do if v.id==id then v.level=level;return end end
  s.Trump.list[#s.Trump.list+1]={id=id,level=level}
end
local function monthly(s,now,id)
  -- Month is computed in Beijing, not the host/device locale. Forward-only.
  local month=tonumber(os.date('!%Y%m',now+28800))
  if not s.trumpExchangeMonth then s.trumpExchangeMonth=month
  elseif month>s.trumpExchangeMonth then s.trumpExchangeMonth=month;s.role.trumpConvertFromRulai={}end
  s.role.trumpConvertFromRulai=s.role.trumpConvertFromRulai or {}
  for _,v in ipairs(s.role.trumpConvertFromRulai)do if v.id==id then return v end end
  local v={id=id,num=0};table.insert(s.role.trumpConvertFromRulai,v);return v
end
function R.refresh(O)
  local s=O.state;local month=tonumber(os.date('!%Y%m',T.now(O)+28800))
  if not s.trumpExchangeMonth then
    if s.role.trumpConvertFromRulai and #s.role.trumpConvertFromRulai>0 then s.trumpExchangeMonth=month;return true end
  elseif month>s.trumpExchangeMonth then s.trumpExchangeMonth=month;s.role.trumpConvertFromRulai={};return true end
  return false
end
function R.clientMonth()
  local O=Offline;local ok,err=pcall(require('offline/ViewRefresh').run,O,
    {'role','trumpExchangeMonth'},R.refresh)
  if not ok then if messagebox then messagebox:create1('法宝',tostring(err))end;return false end
  TrumpModel:InitMonthExchangeList()
  for _,v in ipairs(O.state.role.trumpConvertFromRulai or {})do
    if TrumpModel.monthExchangeList[v.id]then TrumpModel.monthExchangeList[v.id].current=v.num end
  end
  return true
end
function R.nimbus(O,req)
  E.run(O,req,function()
    requireOpen(O);local id=req.msg2s.market.nimbus.id
    local d=assert(card_nimbus_shop_desc[id],'灵气商品不存在')
    E.money(O.state,'tb',-d.Price);E.point(O.state,card_cs_pb.POINTS_NIMBUS,d.Nimbus)
    return {type=card_cs_pb.MARKET,field='market',payload={cmd=card_cs_pb.CARD_MARKET_BUY_NIMBUS}}
  end)
end
function R.execute(O,req)
  local p=card_cs_pb;local q=req.msg2s.trump
  E.run(O,req,function()
    requireOpen(O);F.validate(O.state);local s=O.state;local payload={cmd=q.cmd}
    if q.cmd==p.TRUMP_CALL or q.cmd==p.TRUMP_LVUP then
      local id=q.trump.id;local current=F.trumpLevel(s,id)
      assert(E.uint(id)and id>0,'法宝ID无效')
      if id==p.TRUMP_C_YIN or id==p.TRUMP_C_YANG then
        assert(q.cmd==p.TRUMP_LVUP and q.trump.level==current,'通用法宝请求必须提交当前等级')
        assert(current+1<=s.role.level*Rules.commonMaxMultiplier,'通用法宝等级不能超过玩家等级的两倍')
        local d=assert(card_trump_comm_desc[id*1000+current+1],'通用法宝已达到配置上限')
        assert(d.TrumpID==id and d.Level==current+1,'通用法宝配置无效')
        E.money(s,'by',-d.UpgradeGold);E.point(s,p.POINTS_NIMBUS,-d.UpgradeNimbus)
        setLevel(s,id,current+1);payload.trump={id=id,level=current+1}
        return {type=p.TRUMP_CMD,field='trump',payload=payload}
      end
      if q.cmd==p.TRUMP_CALL then assert(current==0 and q.trump.level==1,'专属法宝已存在或召唤等级无效')
      else assert(current>0 and q.trump.level==current,'法宝等级已变化，请刷新后操作')end
      local d=assert(card_trump_desc[id*1000+current+1],'专属法宝已满级或配置不存在')
      assert(d.TrumpID==id and d.Level==current+1 and current<d.LevelMax,'法宝等级配置不符')
      E.score(s,d.ScoreID,-d.UpgradeScoreNum);E.point(s,p.POINTS_NIMBUS,-d.UpgradeNimbus);E.money(s,'by',-d.UpgradeGold)
      setLevel(s,id,current+1);payload.trump={id=id,level=current+1}
    elseif q.cmd==p.TRUMP_DISASSEMBLY then
      local id,current=q.trump.id,F.trumpLevel(s,q.trump.id)
      assert(E.uint(id)and id>2 and current>0 and current==q.trump.level,'要拆解的法宝不存在或等级已变化')
      local d=assert(card_trump_desc[id*1000+current],'法宝配置不存在')
      assert(not Rules.godCards[id],'神卡法宝无法拆解')
      assert(current<d.LevelMax,'满阶法宝无法拆解')
      -- The original UI forbids every max-level decomposition. A trained Fofa
      -- account with contradictory lower-level Trump evidence is never guessed.
      local info=F.info(s,F.character(d.HeroID))
      assert(info.level==0 and info.consumeBook==0,'该角色已有佛法进度，当前法宝记录无法安全拆解')
      E.money(s,'tb',-d.DisassemblyTb)
      E.score(s,d.ScoreID,d.DisassemblyScoreNum);E.point(s,p.POINTS_NIMBUS,d.DisassemblyNimbus)
      for i,v in ipairs(s.Trump.list)do if v.id==id then table.remove(s.Trump.list,i);break end end
      payload.trump={id=id,level=current}
    elseif q.cmd==p.TRUMP_SCORE_TO_COMM or q.cmd==p.TRUMP_COMM_TO_SCORE or q.cmd==p.TRUMP_COMMMAGIC_TO_SPECIFIC
      or q.cmd==p.TRUMP_RULAI_TO_SCORE then
      local id,n=q.convert.id,E.count(q.convert.num);local d=assert(card_scoredesc[id],'法宝精华不存在')
      assert(d.Type==p.RES_CARD_SCORE_TRUMP,'只能兑换原配置法宝精华')
      if q.cmd==p.TRUMP_SCORE_TO_COMM then
        assert(d.ConvertToComm>0,'该精华不能转换为混沌精华')
        E.score(s,id,-n);E.score(s,p.TRUMP_FRACTION_REPLACER_ID,n*d.ConvertToComm)
      elseif q.cmd==p.TRUMP_COMM_TO_SCORE then
        assert(d.ConvertFromComm>0,'该精华不能用混沌精华兑换')
        E.score(s,p.TRUMP_FRACTION_REPLACER_ID,-n*d.ConvertFromComm);E.score(s,id,n)
      elseif q.cmd==p.TRUMP_COMMMAGIC_TO_SPECIFIC then
        assert(d.ConvertFromCommMagic>0,'该精华不能用万能法宝兑换')
        E.score(s,p.TRUMP_COMM_MAGIC_ID,-n*d.ConvertFromCommMagic);E.score(s,id,n)
      else
        assert(d.ConvertFromRulaiMax>0 and id~=p.TRUMP_FRACTION_RULAI_ID,'该精华不支持如来法宝精华特殊兑换')
        local v=monthly(s,T.now(O),id)
        -- 中央开关：不限次数时后端不再按每月量拒绝；v.num 继续作为真实统计累加，
        -- 月末仍按北京时区重计。有限次时保留原每月上限校验。
        if not Rules.rulaiExchangeUnlimited then
          assert(v.num+n<=d.ConvertFromRulaiMax,'本月特殊兑换数量已达上限')
        end
        E.score(s,p.TRUMP_FRACTION_RULAI_ID,-n);E.score(s,id,n);v.num=v.num+n
        payload.convertFromRulai={id=id,num=v.num}
      end
      payload.convert={id=id,num=n}
    else error('此法宝操作尚未恢复，不扣除材料')end
    return {type=p.TRUMP_CMD,field='trump',payload=payload}
  end)
end
function R.batch(O,req)
  local p=card_cs_pb;local q=req.msg2s.trumpList
  E.run(O,req,function()
    requireOpen(O);F.validate(O.state)
    assert(q.cmd==p.TRUMP_SCORE_TO_COMM,'批量法宝操作类型不支持')
    local max=0;for _,d in pairs(card_trump_desc)do if d.Level==1 then max=max+1 end end
    assert(#q.convertList>0 and #q.convertList<=max,'批量精华列表无效')
    local seen,total,list={},0,{}
    for _,v in ipairs(q.convertList)do
      assert(E.uint(v.id)and v.id>2 and not seen[v.id],'批量法宝ID重复或无效');seen[v.id]=true
      assert(v.id~=p.TRUMP_FRACTION_RULAI_ID%100000/10,'如来法宝精华不允许一键分解')
      local lv=F.trumpLevel(O.state,v.id);local d=assert(card_trump_desc[v.id*1000+lv],'批量分解法宝尚未持有')
      assert(lv==d.LevelMax,'只允许一键分解满阶法宝的多余精华')
      -- Original button includes full-level entries whose excess count is zero.
      assert(E.uint(v.num),'精华数量无效');local score=assert(card_scoredesc[d.ScoreID])
      assert(score.ConvertToComm>0,'精华没有原转换比例')
      E.score(O.state,d.ScoreID,-v.num);E.score(O.state,p.TRUMP_FRACTION_REPLACER_ID,v.num*score.ConvertToComm)
      total=total+v.num;list[#list+1]={id=v.id,num=v.num}
    end
    assert(total>0,'没有可分解的精华')
    return {type=p.TRUMP_CMD_LIST,field='trumpList',payload={cmd=q.cmd,convertList=list}}
  end)
end
return R
