-- Head icons only. Do not mutate the shared art config or combat/home scale.
local H={centers={
 [130]={.65,.55},[140]={.43,.55},[150]={.44,.60},[200]={.60,.57},[201]={.66,.51},[210]={.64,.59},
 [211]={.50,.55},[212]={.62,.59},[213]={.43,.58},[214]={.53,.48},[215]={.59,.48},[300]={.40,.55},
 [304]={.51,.65},[305]={.53,.55},[306]={.61,.53},[307]={.50,.56},[308]={.61,.51},[309]={.50,.50},[310]={.59,.49},
 [311]={.45,.61},[312]={.44,.47},[313]={.61,.56},[401]={.58,.55},[402]={.54,.52},[403]={.65,.53},
 [404]={.53,.55},[405]={.53,.59},[409]={.42,.57},[410]={.46,.58},[411]={.50,.58},[412]={.59,.58},
 [413]={.55,.57},[414]={.53,.52},[415]={.40,.43},[416]={.48,.49}
}}
-- Face-dominant portraits, calibrated from each shipped source texture.
-- Bajie/Tangseng/Wukong retain the exact native closeups chosen as references.
H.portraits={
 [21615100]={width=500,height=500,faceX=259.5,faceY=177.5,faceBox={237,149,282,206}},
 [21615130]={width=200,height=200,faceX=128.5,faceY=107.0,faceBox={110,77,147,137}},
 [21615140]={width=200,height=200,faceX=86.5,faceY=110.0,faceBox={66,84,107,136}},
 [21615150]={width=200,height=200,faceX=83.5,faceY=114.0,faceBox={61,88,106,140}},
 [21615200]={width=200,height=200,faceX=119.5,faceY=113.0,faceBox={97,82,142,144}},
 [21615201]={width=200,height=200,faceX=110.5,faceY=99.0,faceBox={90,71,131,127}},
 [21615210]={width=200,height=200,faceX=96.0,faceY=104.5,faceBox={63,66,129,143}},
 [21615211]={width=200,height=200,faceX=100.0,faceY=115.0,faceBox={71,84,129,146}},
 [21615212]={width=200,height=200,faceX=103.0,faceY=114.5,faceBox={78,87,128,142}},
 [21615213]={width=200,height=200,faceX=71.5,faceY=118.5,faceBox={47,91,96,146}},
 [21615214]={width=200,height=200,faceX=96.0,faceY=107.5,faceBox={53,59,139,156}},
 [21615215]={width=200,height=200,faceX=89.0,faceY=110.0,faceBox={62,83,116,137}},
 [21615300]={width=200,height=200,faceX=78.5,faceY=111.0,faceBox={53,82,104,140}},
 [21615301]={width=500,height=500,faceX=213.0,faceY=152.0,faceBox={198,133,228,171}},
 [21615303]={width=500,height=500,faceX=251.0,faceY=140.0,faceBox={224,111,278,169}},
 [21615304]={width=200,height=200,faceX=87.0,faceY=115.5,faceBox={61,82,113,149}},
 [21615305]={width=200,height=200,faceX=99.0,faceY=104.5,faceBox={75,75,123,134}},
 [21615306]={width=200,height=200,faceX=108.5,faceY=102.0,faceBox={87,72,130,132}},
 [21615307]={width=200,height=200,faceX=82.0,faceY=102.5,faceBox={58,76,106,129}},
 [21615308]={width=200,height=200,faceX=96.0,faceY=109.5,faceBox={78,84,114,135}},
 [21615309]={width=200,height=200,faceX=99.5,faceY=120.5,faceBox={75,88,124,153}},
 [21615310]={width=200,height=200,faceX=73.0,faceY=85.5,faceBox={46,59,100,112}},
 [21615311]={width=200,height=200,faceX=102.5,faceY=110.5,faceBox={78,80,127,141}},
 [21615312]={width=200,height=200,faceX=99.0,faceY=73.5,faceBox={62,35,136,112}},
 [21615313]={width=200,height=200,faceX=114.0,faceY=89.0,faceBox={89,61,139,117}},
 [21615400]={width=500,height=500,faceX=262.0,faceY=167.5,faceBox={242,145,282,190}},
 [21615401]={width=200,height=200,faceX=95.5,faceY=94.0,faceBox={73,62,118,126}},
 [21615402]={width=200,height=200,faceX=96.5,faceY=96.0,faceBox={75,66,118,126}},
 [21615403]={width=200,height=200,faceX=110.5,faceY=93.5,faceBox={83,59,138,128}},
 [21615404]={width=200,height=200,faceX=95.0,faceY=104.5,faceBox={67,72,123,137}},
 [21615405]={width=200,height=200,faceX=106.0,faceY=118.0,faceBox={81,87,131,149}},
 [21615406]={width=500,height=500,faceX=255.0,faceY=181.5,faceBox={233,151,277,212}},
 [21615409]={width=200,height=200,faceX=91.0,faceY=95.5,faceBox={67,69,115,122}},
 [21615410]={width=200,height=200,faceX=83.5,faceY=108.5,faceBox={59,84,108,133}},
 [21615411]={width=200,height=200,faceX=81.0,faceY=118.0,faceBox={58,91,104,145}},
 [21615412]={width=200,height=200,faceX=85.0,faceY=99.5,faceBox={61,73,109,126}},
 [21615413]={width=200,height=200,faceX=96.5,faceY=104.0,faceBox={78,78,115,130}},
 [21615414]={width=200,height=200,faceX=97.0,faceY=80.5,faceBox={77,53,117,108}},
 [21615415]={width=200,height=200,faceX=82.0,faceY=92.5,faceBox={59,64,105,121}},
 [21615416]={width=200,height=200,faceX=82.5,faceY=94.5,faceBox={62,66,103,123}},
}
H.offsets={[21615110]=0,[21615120]=0,[21615302]=0}
function H.apply(id,config,size)
 if require('offline/PutiCostume').classic(id) then return config end
 local hero=card_hero_desc[id]
 if size~=0 or not hero or hero.StrenLevel~=5 then return config end
 local portrait=H.portraits[id]
 if portrait then
  local out={};for k,v in pairs(config)do out[k]=v end
  local left,right,bottom,top=math.huge,-math.huge,math.huge,-math.huge
  for _,p in ipairs(config['多边形'])do left=math.min(left,p.x);right=math.max(right,p.x);bottom=math.min(bottom,p.y);top=math.max(top,p.y)end
  local box=portrait.faceBox
  local scale=math.min((right-left)*.74/(box[3]-box[1]),(top-bottom)*.77/(box[4]-box[2]))
  out['缩放值']=scale
  out['源图片x']=(left+right)/2-(portrait.faceX-portrait.width/2)*scale
  out['源图片y']=(bottom+top)/2-5-(portrait.height/2-portrait.faceY)*scale
  return out
 end
 local custom=require('offline/EvolutionArt').entries[id]
 local factor=custom and 1.65 or 1.1
 if custom and(id%1000==140 or id%1000==415 or id%1000==416)then factor=2.0 end
 local out={};for k,v in pairs(config)do out[k]=v end
 out['缩放值']=(out['缩放值']or 1)*factor
 out['源图片x']=(out['源图片x']or 0)*factor
 out['源图片y']=(out['源图片y']or 0)*factor
 if custom then
  local center=assert(H.centers[id%1000],'缺少进化头像中心')
  out['源图片x']=out['源图片x']+(100-center[1]*200)*out['缩放值']
  out['源图片y']=out['源图片y']+(center[2]*200-100)*out['缩放值']
 end
 if hero.MaxLevel==120 then out['源图片y']=out['源图片y']+(H.offsets[id]or -14)end
 return out
end
return H
