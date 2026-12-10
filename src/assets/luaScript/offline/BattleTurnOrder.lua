local B={}
function B.build(allies,enemies,alternating)
 local order={}
 if not alternating then
  for _,units in ipairs({allies,enemies})do for _,u in ipairs(units)do order[#order+1]=u end end
  return order
 end
 local slots={{},{}}
 for camp,units in ipairs({allies,enemies})do for _,u in ipairs(units)do
  assert(type(u.pos)=='number'and u.pos%1==0 and u.pos>=1 and u.pos<=6 and not slots[camp][u.pos],'千层塔站位无效或重复')
  slots[camp][u.pos]=u
 end end
 for pos=1,6 do for camp=1,2 do local u=slots[camp][pos];if u then order[#order+1]=u end end end
 return order
end
return B
