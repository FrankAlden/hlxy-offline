-- Use the same target whenever gameplay scenes reset the director.
local P={fps=144}
function P.apply()
  local fps=P.fps
  if fps~=60 and fps~=120 and fps~=144 then fps=60 end
  CCDirector:sharedDirector():setAnimationInterval(1/fps)
  return fps
end
return P
