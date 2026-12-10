-- Face centers measured on the shipped full portraits, in top-left UV space.
-- Home long-card placement only; the original crop, scale and frame stay intact.
local H={centers={
 [21615100]={0.52761,0.37116},
 [21615130]={0.53,0.42},
 [21615140]={0.43,0.51},
 [21615150]={0.49,0.42},
 [21615200]={0.52,0.40},
 [21615201]={0.52,0.44},
 [21615210]={0.53,0.36},
 [21615211]={0.48,0.49},
 [21615212]={0.45,0.47},
 [21615213]={0.36,0.48},
 [21615214]={0.50,0.35},
 [21615215]={0.48,0.43},
 [21615300]={0.456,0.44},
 [21615301]={0.42638,0.31595},
 [21615303]={0.50,0.26},
 [21615304]={0.44,0.42},
 [21615305]={0.41,0.44},
 [21615306]={0.55,0.34},
 [21615307]={0.44,0.39},
 [21615308]={0.50,0.41},
 [21615309]={0.46319,0.35276},
 [21615310]={0.36,0.42},
 [21615311]={0.46,0.33},
 [21615312]={0.52,0.34},
 [21615313]={0.56,0.36},
 [21615400]={0.5235284,0.3449294},
 [21615401]={0.50,0.27},
 [21615402]={0.57,0.35},
 [21615403]={0.502,0.34},
 [21615404]={0.60,0.41},
 [21615405]={0.53,0.42},
 [21615406]={0.52393,0.37761},
 [21615409]={0.43,0.39},
 [21615410]={0.46,0.42},
 [21615411]={0.46,0.36},
 [21615412]={0.41,0.39},
 [21615413]={0.52,0.40},
 [21615414]={0.43,0.39},
 [21615415]={0.45,0.36},
 [21615416]={0.34,0.40},
}}
function H.position(id,config,size,scale,x,y)
  local face=H.centers[id]
  if not face or require('offline/PutiCostume').classic(id)then return x,y end
  local left,right,bottom,top=math.huge,-math.huge,math.huge,-math.huge
  for _,v in ipairs(config['多边形'])do
    left=math.min(left,v.x);right=math.max(right,v.x)
    bottom=math.min(bottom,v.y);top=math.max(top,v.y)
  end
  return (left+right)/2-(face[1]-.5)*size.width*scale,
    (bottom+top)/2-(.5-face[2])*size.height*scale
end
return H
