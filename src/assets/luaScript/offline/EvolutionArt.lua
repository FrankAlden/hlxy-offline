-- 34 independently generated original-style evolved cards; originals retained in project art.
-- User-authorized 500px RGBA card assets + reviewed 200px hair-and-face portraits.
local A={entries={
 [21615130]={path='cardImage/image/evolution120/130.png',head='cardImage/image/evolution120/130_head.png',width=500,height=500,sourceSpan=500},
 [21615140]={path='cardImage/image/evolution120/140.png',head='cardImage/image/evolution120/140_head.png',width=500,height=500,sourceSpan=500},
 [21615150]={path='cardImage/image/evolution120/150.png',head='cardImage/image/evolution120/150_head.png',width=500,height=500,sourceSpan=500},
 [21615200]={path='cardImage/image/evolution120/200.png',head='cardImage/image/evolution120/200_head.png',width=500,height=500,sourceSpan=500},
 [21615201]={path='cardImage/image/evolution120/201.png',head='cardImage/image/evolution120/201_head.png',width=500,height=500,sourceSpan=500},
 [21615210]={path='cardImage/image/evolution120/210.png',head='cardImage/image/evolution120/210_head.png',width=500,height=500,sourceSpan=500},
 [21615211]={path='cardImage/image/evolution120/211.png',head='cardImage/image/evolution120/211_head.png',width=500,height=500,sourceSpan=500},
 [21615212]={path='cardImage/image/evolution120/212.png',head='cardImage/image/evolution120/212_head.png',width=500,height=500,sourceSpan=500},
 [21615213]={path='cardImage/image/evolution120/213.png',head='cardImage/image/evolution120/213_head.png',width=500,height=500,sourceSpan=500},
 [21615214]={path='cardImage/image/evolution120/214.png',head='cardImage/image/evolution120/214_head.png',width=500,height=500,sourceSpan=500},
 [21615215]={path='cardImage/image/evolution120/215.png',head='cardImage/image/evolution120/215_head.png',width=500,height=500,sourceSpan=500},
 [21615300]={path='cardImage/image/evolution120/300.png',head='cardImage/image/evolution120/300_head.png',width=500,height=500,sourceSpan=500},
 [21615304]={path='cardImage/image/evolution120/304.png',head='cardImage/image/evolution120/304_head.png',width=500,height=500,sourceSpan=500},
 [21615305]={path='cardImage/image/evolution120/305.png',head='cardImage/image/evolution120/305_head.png',width=500,height=500,sourceSpan=500},
 [21615306]={path='cardImage/image/evolution120/306.png',head='cardImage/image/evolution120/306_head.png',width=500,height=500,sourceSpan=554},
 [21615307]={path='cardImage/image/evolution120/307.png',head='cardImage/image/evolution120/307_head.png',width=500,height=500,sourceSpan=500},
 [21615308]={path='cardImage/image/evolution120/308.png',head='cardImage/image/evolution120/308_head.png',width=500,height=500,sourceSpan=500},
 [21615309]={path='cardImage/image/evolution120/309.png',head='cardImage/image/evolution120/309_head.png',width=500,height=500,sourceSpan=500},
 [21615310]={path='cardImage/image/evolution120/310.png',head='cardImage/image/evolution120/310_head.png',width=500,height=500,sourceSpan=500},
 [21615311]={path='cardImage/image/evolution120/311.png',head='cardImage/image/evolution120/311_head.png',width=500,height=500,sourceSpan=500},
 [21615312]={path='cardImage/image/evolution120/312.png',head='cardImage/image/evolution120/312_head.png',width=500,height=500,sourceSpan=500},
 [21615313]={path='cardImage/image/evolution120/313.png',head='cardImage/image/evolution120/313_head.png',width=500,height=500,sourceSpan=800},
 [21615401]={path='cardImage/image/evolution120/401.png',head='cardImage/image/evolution120/401_head.png',width=500,height=500,sourceSpan=500},
 [21615402]={path='cardImage/image/evolution120/402.png',head='cardImage/image/evolution120/402_head.png',width=500,height=500,sourceSpan=500},
 [21615403]={path='cardImage/image/evolution120/403.png',head='cardImage/image/evolution120/403_head.png',width=500,height=500,sourceSpan=556},
 [21615404]={path='cardImage/image/evolution120/404.png',head='cardImage/image/evolution120/404_head.png',width=500,height=500,sourceSpan=500},
 [21615405]={path='cardImage/image/evolution120/405.png',head='cardImage/image/evolution120/405_head.png',width=500,height=500,sourceSpan=500},
 [21615409]={path='cardImage/image/evolution120/409.png',head='cardImage/image/evolution120/409_head.png',width=500,height=500,sourceSpan=500},
 [21615410]={path='cardImage/image/evolution120/410.png',head='cardImage/image/evolution120/410_head.png',width=500,height=500,sourceSpan=500},
 [21615411]={path='cardImage/image/evolution120/411.png',head='cardImage/image/evolution120/411_head.png',width=500,height=500,sourceSpan=500},
 [21615412]={path='cardImage/image/evolution120/412.png',head='cardImage/image/evolution120/412_head.png',width=500,height=500,sourceSpan=500},
 [21615413]={path='cardImage/image/evolution120/413.png',head='cardImage/image/evolution120/413_head.png',width=500,height=500,sourceSpan=558},
 [21615414]={path='cardImage/image/evolution120/414.png',head='cardImage/image/evolution120/414_head.png',width=500,height=500,sourceSpan=500},
 [21615415]={path='cardImage/image/evolution120/415.png',head='cardImage/image/evolution120/415_head.png',width=500,height=500,sourceSpan=500},
 [21615416]={path='cardImage/image/evolution120/416.png',head='cardImage/image/evolution120/416_head.png',width=500,height=500,sourceSpan=500}
}}
function A.card(id,config,size)
 if require('offline/PutiCostume').classic(id) then return nil,config end
 local d=A.entries[id];if not d then return nil,config end
 local out={};for k,v in pairs(config)do out[k]=v end
 if size==0 then
  out['源图片x']=0;out['源图片y']=0;out['缩放值']=0.42
  return d.head,out
 end
 out['缩放值']=out['缩放值']*d.sourceSpan/500
 return d.path,out
end
return A
