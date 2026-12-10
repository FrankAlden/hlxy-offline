local E={}
local Items=require('offline/JourneyItems')
local encounters={
 {realm=1,name="老猴的桃园",story="山坳里有一片桃园，篱笆是新修的。一只独眼老猴坐在园门口编筐。\n它说这园子是替一位故人看的，那人走了很多年，桃子年年熟，年年没人来吃。\n它看了你们很久，问愿不愿意帮它摘一天桃。",choices={"帮它摘一天桃","陪它坐着，听它讲那位故人","留下些钱，让它修修篱笆（30 金币）"},result="摘桃要爬高，一天下来，腿脚利索了不少。"},
 {realm=2,name="河边的豆腐坊",story="河边有间豆腐坊，石磨在转，豆浆的香味飘出来很远。一个年轻媳妇在磨豆子，她的丈夫在点卤。\n她说今天的豆腐做多了，卖不完，要是你们饿了，可以吃一块，不要钱。\n豆腐坊的门口挂着一块牌子，写着：卖豆腐，也卖豆腐脑。",choices={"吃一块豆腐","帮他们磨豆子","买一些豆腐带着（10 金币）"},result="吃多了，胀肚子。"},
 {realm=1,name="歇脚的戏班",story="山脚的空场上搭着半个戏台，一个戏班子正在卸箱子。\n班主是个大嗓门的胖子，说他们要去山那边赶庙会，在这歇一晚。\n武生在翻跟头，琴师在调弦，管箱的老头守着几口大箱子，不让人靠近。",choices={"留下看一晚戏","请武生指点两手","帮着卸箱子挣点钱"},result="戏里那人被压在山下，一句词没有，只是抬着头。你看了很久。"},
 {realm=4,name="灵山脚下",story="走了很久，终于看见了灵山。山很高，山顶上有金光，云在山腰绕着。\n山脚下有个小镇，镇上的人都穿着素衣，说话很轻。镇口有个老和尚，他说上山的人要先洗干净身上的尘土。\n镇里有一口井，井水很清，排着长队，都是等着洗尘的人。",choices={"排队去井边洗尘","直接上山","问老和尚为什么要洗尘"},result="洗尘要给香火钱。"},
 {realm=1,name="帮忙接生",story="山路边有间茅屋，屋里传出女人的叫声，一个汉子在门口急得团团转。\n他说他老婆要生了，接生婆在山那边，来不及去叫了。他问你们谁会接生。\n屋里的叫声越来越大，汉子的脸越来越白。",choices={"进去帮忙","去山那边叫接生婆","陪着汉子在门口等"},result="孩子生下来了，可是母亲没挺过去。"},
 {realm=1,name="古墓里的长明灯",story="你们误入了一座古墓，墓道两边的墙上刻着壁画，画的是一个将军打仗的故事。\n墓道尽头是一扇石门，门缝里透出一点光，是长明灯，烧了不知道多少年。\n门上刻着一行字：入此门者，留一物，取一物。",choices={"留下一件东西，进去","不留东西，硬闯","看完壁画就出去"},result="你留下了一样，拿走了一样。拿走的比留下的好。"},
 {realm=3,name="红孩儿的玩伴",story="山坳里有个小孩，光着脚，穿着红肚兜，正在玩火，火在他手里像球一样跳来跳去。\n他说他以前是红孩儿的玩伴，红孩儿被菩萨带走以后，就没人陪他玩了。\n他问你们能不能陪他玩一会儿。",choices={"陪他玩","问他红孩儿的事","劝他别玩火了"},result="你陪他玩了一下午，他笑得很开心。走的时候，他朝你挥手。"},
 {realm=1,name="哭着的小妖",story="路边的石头后面有哭声。是个刚到你腰那么高的小妖，头上的角还没长硬。\n它说它把大王让送的信弄丢了，回去要挨打，不回去没饭吃。\n它哭得直打嗝，手里还攥着半个啃过的窝头。",choices={"帮它把信找回来","给它点吃的","替它写一封假信"},result="信找到了，它不想送了，它说一个人走不如几个人走，就这么跟上了。"},
 {realm=4,name="灵山的伙房老僧",story="寺院的伙房里有个老僧，在烧火。他烧了一辈子火，脸被烟熏得黑黑的。\n他说他不识字，不会念经，只会烧火。可他说他烧火的时候，心里最静。\n他看见你们，说你们一定饿了，他给你们煮一碗面。",choices={"吃他煮的面","帮他烧火","问他烧了一辈子火悟到了什么"},result="面很好吃，你吃了两碗。"},
}

function E.at(run)
 local candidates={}
 for _,event in ipairs(encounters)do
  if event.realm==run.realm then candidates[#candidates+1]=event end
 end
 if #candidates==0 then return nil end
 return candidates[1+((run.seed+run.floor)%#candidates)]
end

function E.apply(run,event)
 local name=event.name
 if name=='老猴的桃园' or name=='河边的豆腐坊' or name=='灵山的伙房老僧' then
  local delta=({['老猴的桃园']=340,['河边的豆腐坊']=-80,['灵山的伙房老僧']=260})[name]
  for _,card in ipairs(run.cards)do Items.heal(card,delta)end
  if name=='老猴的桃园' then
   for _,card in ipairs(run.cards)do
    if card.hp>0 and card.resID==23100117 then card.growth=card.growth+2;break end
   end
  end
 elseif name=='灵山脚下' then
  run.gold=math.max(0,run.gold-11)
 elseif name=='帮忙接生' then
  for _,card in ipairs(run.cards)do
   if card.hp>0 and card.resID%1000==415 then
    card.apt=card.apt or {3,3,3};card.apt[3]=math.max(1,card.apt[3]-1);break
   end
  end
 elseif name=='古墓里的长明灯' then
  assert(run.bag and #run.bag>0,'需要留下一件背包道具')
  table.remove(run.bag,1)
  run.bag[#run.bag+1]='exp8'
 elseif name=='哭着的小妖' and #run.cards<4 then
  run.cards[#run.cards+1]={resID=23100118,evolution=21200200,growth=0,hp=1000}
 end
end

return E
