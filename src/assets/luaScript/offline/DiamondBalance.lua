-- Diamond balances and purchase credit use exact Lua integers.
local D={maximum=9007199254740991}
function D.valid(n)
 return type(n)=='number'and n>=0 and n%1==0 and n<=D.maximum
end
function D.check(n)
 assert(D.valid(n),'钻石不足或超出精确整数范围');return n
end
return D
