local TrustWork=require('offline/TrustWork')
-- Same Lua literal format, one shared fragment buffer, interned key prefixes and a
-- bounded small-integer text cache.
--
-- Output is byte-identical to the previous implementation: same `pairs` traversal
-- order, same per-call key cache (capped at 128 string keys), same `tostring` for
-- numbers/booleans, same `string.format('%q', ...)` for strings and keys, same
-- `[key]=value,` layout, and the same two depth assertions with the same messages.
--
-- Three accumulation changes, each aimed at the allocation stream rather than the text:
--   1. one shared fragment buffer concatenated once (was: a per-table array whose
--      entries were each built by a four-way concatenation)
--   2. the whole `["key"]=` prefix is interned per key, so a key/value pair appends
--      one buffer entry for the prefix instead of separate bracket/key/equals entries
--   3. integers in a bounded common range reuse a cached `tostring` result, because the
--      value stream of a save is dominated by small integers (level, xp, star, pos)
--
-- A pure-array `for i=1,n` fast path was measured and REJECTED: it is not byte-identical.
-- Tables such as `state.team` look like sequences but their `pairs` order is not 1..n,
-- so reordering them changes the produced text.
local C={}

-- v82: 原来只缓存 [-256,4096] 的整数；而符文编号(6900万级)、实例编号(百万级)、
-- 属性值等都在范围外，每次存档都要重新 tostring 一遍（6000 个符文 ≈ 3 万个数字）。
-- 改成缓存**所有**数字文本，上限 16384 条，满了就不再新增（已缓存的继续有效）。
-- 输出与原来**逐字节相同**（同一个 tostring 结果）。
-- 例外：0 与 -0.0 在 Lua 里是同一个表键但 tostring 不同（"0"/"-0"），零值一律不进缓存。
local intText={}
local intTextCount=0
local function numText(v)
  local t=intText[v]
  if t~=nil then return t end
  t=(v%1==0 and math.abs(v)>=1e14)and string.format('%.0f',v)or tostring(v)
  if v~=0 and intTextCount<16384 then intText[v]=t;intTextCount=intTextCount+1 end
  return t
end

-- v84: 已注册的只读子树可以复用上次生成的文本（见 RuneEquipment 的符文指纹）。
-- 键用弱表，表被换掉不会留引用；命中时写出的就是同一个 writer 产生的同一段文本。
local memoFn=setmetatable({},{__mode='k'})
local memoText=setmetatable({},{__mode='k'})
function C.memoize(tbl,fn)
  -- 同一个表重复注册（每次存档都会调一次）不能清掉已缓存的文本
  if memoFn[tbl]~=fn then memoFn[tbl]=fn;memoText[tbl]=nil end
end

function C.literal(value)
  local buf={};local count=0
  local prefix={};local prefixCount=0
  local write
  local function writeTable(v,depth)
    count=count+1;buf[count]='{'
    for k,x in pairs(v)do TrustWork.check('serialize')
      assert(depth+1<30,'save depth exceeded')
      if type(k)=='string' then
        local p=prefix[k]
        if not p then
          p='['..string.format('%q',k)..']='
          if prefixCount<128 then prefix[k]=p;prefixCount=prefixCount+1 end
        end
        count=count+1;buf[count]=p
      else
        count=count+1;buf[count]='['
        write(k,depth+1)
        count=count+1;buf[count]=']='
      end
      write(x,depth+1)
      count=count+1;buf[count]=','
    end
    count=count+1;buf[count]='}'
  end
  local function writeMemo(v,depth,stamp)
    local savedBuf,savedCount=buf,count
    buf={};count=0
    writeTable(v,depth)
    local text=table.concat(buf)
    buf,count=savedBuf,savedCount
    memoText[v]={stamp=stamp,text=text}
    count=count+1;buf[count]=text
  end
  write=function(v,depth)
    assert(depth<30,'save depth exceeded')
    local kind=type(v)
    if kind=='number' then
      assert(v==v and math.abs(v)<=9007199254740991)
      local text=numText(v)
      count=count+1;buf[count]=text;return
    end
    if kind=='string' then count=count+1;buf[count]=string.format('%q',v);return end
    if kind=='boolean' then count=count+1;buf[count]=tostring(v);return end
    assert(kind=='table','unsupported save value')
    local ff=memoFn[v]
    if not ff then writeTable(v,depth);return end
    local stamp=ff(v);local m=memoText[v]
    if m and m.stamp==stamp then count=count+1;buf[count]=m.text;return end
    writeMemo(v,depth,stamp)
  end
  write(value,0)
  return table.concat(buf)
end
return C
