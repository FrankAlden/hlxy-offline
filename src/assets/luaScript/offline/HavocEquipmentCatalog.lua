-- Source evidence only; generated from original card_scoredesc Type==4 by build/gen_havoc_loot.py.
local C={version=1}
local _names={[1]="花果山",[2]="通天路",[3]="斩仙台",[4]="凌霄宝殿",[5]="大雷音寺",[6]="蓬莱仙境",[7]="花果山（炼狱）",[8]="通天路（炼狱）",[9]="斩仙台（炼狱）",[10]="凌霄宝殿（炼狱）"}
local _bySet={
[1]={equipment={64110001,64120001,64130001,64140001,64150001,64160001},fragments={}},
[2]={equipment={64210001,64220001,64230001,64240001,64250001,64260001},fragments={}},
[3]={equipment={64310001,64320001,64330001,64340001,64350001,64360001},fragments={64370001,64370002,64370003,64370004,64370005,64370006}},
[4]={equipment={64410001,64420001,64430001,64440001,64450001,64460001},fragments={64470001,64470002,64470003,64470004,64470005,64470006}},
[5]={equipment={64411001,64421001,64431001,64441001,64451001,64461001},fragments={64471001,64471002,64471003,64471004,64471005,64471006}},
[6]={equipment={64510001,64520001,64530001,64540001,64550001,64560001},fragments={64570001,64570002,64570003,64570004,64570005,64570006}},
[7]={equipment={64511001,64521001,64531001,64541001,64551001,64561001},fragments={64571001,64571002,64571003,64571004,64571005,64571006}},
[8]={equipment={64610001,64620001,64630001,64640001,64650001,64660001},fragments={64670001,64670002,64670003,64670004,64670005,64670006}},
}
function C.equipment(setID)local s=_bySet[setID];return (s and s.equipment) or {} end
function C.fragments(setID)local s=_bySet[setID];return (s and s.fragments) or {} end
function C.setIDs()local t={}for k in pairs(_bySet)do t[#t+1]=k end;table.sort(t);return t end
function C.mapName(mapID)return _names[mapID] end
function C.get()local maps={}for mid,name in pairs(_names)do maps[mid]={id=mid,name=name}end return {maps=maps,bySet=_bySet} end
return C
