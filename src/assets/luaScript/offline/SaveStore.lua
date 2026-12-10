-- Missing files are different from unreadable/corrupt files. Never turn a
-- failed load into a new account. All paths are the existing save's siblings.
local S={}
function S.read(path)
  local f,err,code=io.open(path,'rb')
  if not f then return nil,code==2 and 'missing' or ('读取失败: '..tostring(err)) end
  local ok,value=pcall(function()
    local text=assert(f:read('*a'),'读取失败')
    assert(text:match('^return%s*{'),'格式无效')
    local fn=assert(loadstring(text));setfenv(fn,{})
    local t=fn()
    assert(type(t)=='table' and t.version==1,'版本无效')
    for _,key in ipairs({'cards','team','cleared','role'})do
      assert(type(t[key])=='table','字段无效: '..key)
    end
    assert(type(t.role.level)=='number' and t.role.level>=1,'玩家等级无效')
    return t
  end)
  f:close()
  if ok then return value,'ok' end
  return nil,'内容损坏: '..tostring(value)
end

local function write(path,text)
  local f=assert(io.open(path,'wb'),'无法写入本地存档')
  local ok,err=pcall(function()
    assert(f:write(text),'本地存档写入失败')
    assert(f:flush(),'本地存档刷新失败')
  end)
  local closed=f:close()
  assert(ok,err);assert(closed,'本地存档关闭失败')
end

function S.commit(O,text)
  local path=O.path()
  write(path..'.tmp',text)
  local backupReady=false
  -- A corrupt primary must not replace the good backup we just recovered.
  if not O.recoveredFromBackup then
    local old=io.open(path,'rb')
    if old then
      local contents=old:read('*a');old:close()
      if contents then
        backupReady=pcall(write,path..'.bak.pending',contents)
      end
    end
  end
  assert(os.rename(path..'.tmp',path),'本地存档写入失败')
  -- Commit point above. Backup maintenance cannot invalidate that commit.
  -- A failed primary rename leaves BOTH previous files unchanged.
  if backupReady then pcall(os.rename,path..'.bak.pending',path..'.bak') end
  O.recoveredFromBackup=nil
end
return S
