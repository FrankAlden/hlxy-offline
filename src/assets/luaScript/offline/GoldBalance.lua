-- Local gold uses exact Lua integers beyond the original uint32 wire limit.
local G={maximum=9007199254740991}
function G.valid(n)
 return type(n)=='number'and n>=0 and n%1==0 and n<=G.maximum
end
function G.check(n)
 assert(G.valid(n),'金币不足或超出精确整数范围');return n
end
return G
