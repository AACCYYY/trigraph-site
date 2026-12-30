/* One Bag: every passenger, what they own and which rules they meet. No DOM here.
   items: which rule each thing arrives with. rules: [kind, ...what]. wear: the rule from which clothes may be worn. */
const TRIPS={
  you:{rows:6,wear:5,use:1,nouse:'globe',day:[1,10],items:{tees:1,jeans:1,shoes:1,book:1,umbrella:1,dryer:1,shampoo:1,pouch:2,tooth:2,sun:2,laptop:3,jacket:5,globe:8,sock:10},
    rules:[['all'],['pouch'],['edge','elec','top'],['rows',5],['kg',7],['edge',['shoes'],'bottom',1],['block','cat','elec'],['soft','globe'],['inpouch',['globe']],['full']]},
  nana:{rows:5,wear:5,day:[2,6],bag:['#d85a86','#a3305f','#e88aab'],items:{borek:1,frame:1,wool:1,slip:1,cardi:1,thermos:3,pickles:4},
    rules:[['all'],['up',['borek']],['soft','frame'],['near','pickles','wool'],['kg',4.8],['gap',2,2]]},
  kid:{rows:5,wear:4,day:[1,5],bag:['#f9bd3a','#b9720f','#ffd97a'],items:{dino:1,teddy:1,rocks:1,crayons:1,boots:1,robot:3,rain:4,plane:5},spots:['0,0','1,2','2,5','0,5'],
    rules:[['all'],['apart',['dino'],['teddy']],['corner',['robot']],['kg',5.1],['block','friend',['dino','rocks']],['edge',['rocks'],'bottom']]},
  snow:{rows:5,wear:5,day:[4,1],bag:['#7fb6dc','#3b6d9c','#b4d8ee'],items:{coal:1,broom:1,tophat:1,scarf:1,carrots:1,pouch:2,cubes:2,pops:2,fan:3,umbrella:5,book:5,ball:6},
    rules:[['all'],['pouch'],['edge',['fan'],'top'],['apart',['carrots'],['coal','tophat']],['max',1],['inpouch',['ball']]]},
  chef:{rows:5,wear:5,day:[5,9],bag:['#f0553c','#9f2d1b','#ff8a73'],items:{baguette:1,cheese:1,pan:1,whisk:1,apron:1,toque:1,pouch:3,oil:3,sauce:3},spots:['0,3','1,5','2,1','3,4'],
    rules:[['all'],['apart',['cheese'],['apron','toque']],['pouch'],['block','lobster',['pan','whisk']],['kg',5.6],['edge',['baguette'],'side']]},
  vamp:{rows:5,wear:5,day:[10,8],bag:['#523688','#2f1c56','#7f5cba'],items:{cape:1,candle:1,mirror:1,umbrella:1,book:1,garlic:2,pouch:3,juice:3,sun:3,tooth:3,tophat:5},spots:['0,0','0,2','0,4','0,6'],
    rules:[['all'],['alone','garlic'],['pouch'],['block','bat',['candle']],['kg',5.2],['middle',['mirror']]]},
  astro:{rows:4,wear:5,day:[8,10],bag:['#c9cbd6','#6d7086','#e9eaf0'],items:{helmet:1,flag:1,rock:1,mboots:1,gloves:1,plant:1,jet:3,book:5,tees:5,fedora:5,nut:6},
    rules:[['all'],['up',['plant','flag']],['edge',['jet'],'bottom'],['bal',.5],['kg',7.7],['full']]},
  magic:{rows:5,wear:5,day:[6,10],bag:['#2a1a2e','#120a15','#553a5c'],items:{wand:1,cards:1,saw:1,tophat:1,half1:1,half2:1,hanky:5},spots:['1,3','0,2','2,4','0,5'],
    rules:[['all'],['apart',['half1'],['half2']],['near','wand','tophat'],['block','rabbit',['saw']],['max',1],['corner',['half1','half2']]]},
  cats:{rows:6,wear:4,day:[3,8],bag:['#ee9040','#a34d10','#ffb877'],items:{trench:1,fedora:1,wool:1,fish:1,carton:1,fakeid:1,laser:3,tie:4},
    rules:[['all'],['edge',['fakeid'],'top'],['alone','laser'],['on',['trench']],['rows',4],['gap',2,2]]},
  pilot:{rows:5,wear:4,last:1,day:[7,1],bag:['#263f78','#14244a','#5477bf'],items:{uniform:1,pcap:1,manual:1,plane:1,keys:1,pouch:2,coffee:2,tooth:2,shampoo:2,headset:3,tees:4,nut:6},spots:['0,0','0,5','2,4','3,1'],
    rules:[['all'],['pouch'],['edge',['headset'],'top'],['kg',4.8],['block','cat',['headset','plane']],['full']]},
};
