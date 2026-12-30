{
const $=s=>document.querySelector(s),KEY='onebag.v1',calm=matchMedia('(prefers-reduced-motion:reduce)').matches;
const wait=ms=>new Promise(r=>setTimeout(r,calm?Math.min(ms,60):ms));
const stage=$('#stage'),bagEl=$('#bag'),bedEl=$('#bed'),meEl=$('#me'),layer=$('#layer'),ghost=$('#ghost'),plate=$('#plate');
let S,lang='en',mute=0,U=50,geo={},busy=false,drag=null,past=[],els={},focusRule=0,hintFor=null,catNo=0,msgT,shown=[],tick=Date.now();
const t=()=>TEXT[lang],nameOf=id=>t().names[ITEMS[id].opt?id.slice(0,-1):id],more=()=>t().more,tale=()=>TALES[lang][TRIP.who||S.trip],art=id=>ART[id]??=draw(PLANS[id],ALL.indexOf(id)+1);
let BOOK={saves:{},done:{},day:{}}; // half-packed bags, stars, and the daily streak
const copy=o=>JSON.parse(JSON.stringify(o));
const pickTrip=(k,n)=>useTrip(k==='daily'?makeDaily(n):Object.assign(TRIPS[k],{key:k}));
const fresh=(k=S?.trip||'you',n=today())=>{pickTrip(k,n);const l=TRIP.daily?LAST:1;return{trip:k,n:TRIP.daily,level:l,cat:TRIP.cat||null,at:arrive({},1),fails:0,hints:0,ms:0,end:0,order:IDS.filter(i=>ITEMS[i].from===1)}};
const today=()=>{const d=new Date();return Math.round((Date.UTC(d.getFullYear(),d.getMonth(),d.getDate())-Date.UTC(2026,11,29))/864e5)};
/* What the rule cards, agents and passengers say, whoever is flying. */
function says(i){
  if(TRIP.daily){const[k,a,b]=TRIP.rules[i-1],one=x=>nameOf([x].flat()[0]),D=more().D,q=k==='all'?D.all():k==='edge'?D.edge(one(a),b):k==='near'||k==='apart'?D[k](one(a),one(b)):k==='block'?D.block(one(b)):D[k](one(a));return{h:q[0],p:q[1],pen:'',fail:q[2]}}
  if(S.trip==='you'){const R=t().rules[i],A=t().agents[i]||[];return{h:R[0],p:R[1],pen:R[2],fail:t().fail[i],line:A[1],reply:A[2]}}
  const R=tale().rules[i-1];return{h:R[0],p:R[1],pen:R[2],fail:R[3]||t().fail[1],line:R[4],reply:R[5]}}
const agentOf=l=>S.trip==='you'?l:CREW[S.trip]?.[l-2]||2; // who is on shift
const ruleAt=k=>{for(let i=Math.min(S.level,LAST)-1;i>=0;i--)if(TRIP.rules[i][0]===k)return i+1;return 0};
const span=()=>{const[a,b]=TRIP.day;return LAST>1?Math.round(a+(b-a)*(S.level-1)/(LAST-1)):a};
const allDone=()=>Object.keys(TRIPS).filter(k=>k!=='pilot'&&!BOOK.done[k]).length;
function arrive(at,l){for(const id of IDS)if(ITEMS[id].from===l)at[id]={w:'bed',rot:0};return at}
function valid(s){if(!s||!s.at||!Array.isArray(s.order))return false;s.trip??='you';if(s.trip==='daily'?!(s.n===today()||(s.old&&s.n>0&&s.n<today())):!TRIPS[s.trip])return false;pickTrip(s.trip,s.n);const b=TRIP.rules.findIndex(R=>R[0]==='block')+1;
  if(TRIP.key&&s.trip!=='you'&&s.level>=1&&s.level<=LAST){ // a bag saved before this passenger's luggage changed: put the new things on the bed
    for(const i in s.at)if(!IDS.includes(i)||ITEMS[i].from>s.level)delete s.at[i];
    for(const i of IDS)if(ITEMS[i].from<=s.level&&!s.at[i]){s.at[i]={w:'bed',rot:0};s.order.push(i)}
    if(s.cat&&TRIP.spots&&!TRIP.spots.includes(s.cat.r+','+s.cat.c)){const[r,c]=TRIP.spots[0].split(',').map(Number);s.cat={r,c};for(const i in s.at)if(s.at[i].w==='bag'&&cellsOf(i,s.at[i]).some(([y,x])=>y>=r&&y<r+2&&x>=c&&x<c+2))s.at[i]={w:'bed',rot:0}}}
  return s.level>=1&&s.level<=LAST&&Object.keys(s.at).every(i=>IDS.includes(i))&&IDS.every(i=>(ITEMS[i].from<=s.level)===!!s.at[i])&&(!b||s.level<b||!!s.cat)}

/* ---------- sound: see JAZZ ---------- */
const P=(n,o)=>JAZZ.play(n,o),sfx={pick:()=>P('pick'),drop:id=>P(voiceOf(id)),turn:()=>P('turn'),bed:()=>P('bed'),no:()=>P('no'),zip:snag=>P(snag?'zip':'zipq',{rate:1}),shut:()=>P('shut'),stamp:()=>P('stamp'),
  ding:()=>P('ding',{rate:1}),meow:()=>P('meow'),mrrp:()=>P('mrrp'),wear:id=>P({shampoo:'foam',tooth:'brush',sun:'squirt'}[id]||'wear'),plane:()=>P('plane')};
function hearing(){JAZZ.sfx=mute<2;JAZZ.music=mute<1;if(!JAZZ.music)JAZZ.stop();else if(JAZZ.ac&&$('#end').hidden)JAZZ.start()}
const hear=()=>{if(mute>=2||!JAZZ.wake())return;const go=()=>{if(!mute&&!document.hidden&&$('#end').hidden)JAZZ.start()};if(JAZZ.ac.state==='running')go();else{JAZZ.ac.onstatechange=()=>{if(JAZZ.ac.state==='running')go()}}};
for(const e of['pointerdown','mousedown','touchend','pointerup','click','keydown'])addEventListener(e,hear,true); // iPhones unlock on release, Macs on press
document.addEventListener('visibilitychange',()=>{if(document.hidden)JAZZ.stop();else if(JAZZ.ac&&mute<2)hear()});

/* ---------- pieces ---------- */
function make(id){
  const h=ITEMS[id].shape.length,w=ITEMS[id].shape[0].length,e=document.createElement('button');
  e.className='piece '+id;e.type='button';e.dataset.id=id;
  e.innerHTML=`<svg viewBox="0 0 ${w*100} ${h*100}" aria-hidden="true">${art(id)}<g class="hit">${TURNS[id][0].cells.map(([r,c])=>`<rect x="${c*100}" y="${r*100}" width="100" height="100"/>`).join('')}</g></svg>`;
  layer.append(e);return els[id]=e;
}
function put(id,x,y,rot,s=1,z){ // x,y: top left of the turned box, in stage px
  const e=els[id]||make(id),b=turn(id,rot),h=ITEMS[id].shape.length*U,w=ITEMS[id].shape[0].length*U,cx=x+b.w*U*s/2,cy=y+b.h*U*s/2;
  e.style.width=w+'px';e.style.height=h+'px';e.style.transform=`translate(${cx-w/2}px,${cy-h/2}px) rotate(${rot*90}deg) scale(${s})`;
  if(z!==undefined)e.style.zIndex=z;e._={x,y,s,rot};
}
const sideways=()=>innerWidth>=600&&innerWidth<960&&innerHeight<500; // a phone on its side
function measure(){
  const W=stage.clientWidth,side=sideways(),wide=innerWidth>=600&&!side,rows=rowsAt(S.level),top=stage.getBoundingClientRect().top+scrollY,bar=$('#bar'),worn=Object.values(S.at).filter(p=>p.w==='me').length;
  const vh=innerHeight-top-12,H=innerHeight-top;
  let lid,x0,cw,ch,pad,by,bh,sy,mw,mx,my,bx,bw,bedH,bedL=0,wornAt;
  const size=(u,l)=>{U=u;pad=.34*U;lid=l*U;cw=COLS*U+2*pad;ch=rows*U+2*pad};
  if(wide){
    size(Math.max(43,Math.min(W/12.7,vh/13.9,62)),1.62);x0=Math.max(0,(W-12.5*U)/2);by=lid+ch+.36*U;
    Object.assign(bar.style,{left:x0+'px',width:cw+'px',top:by+'px'});bh=bar.offsetHeight;sy=by+bh+.35*U;
    mw=3.3*U;mx=x0+cw+.35*U;my=lid-.75*U;bx=x0+.2*U;bw=(worn>(rows<5?0:3)?8.6:12.2)*U;bedH=Math.max(3.9*U,vh-sy);
    wornAt={left:mx-.2*U+'px',width:mw+.4*U+'px',top:my+mw*2.27+8+'px'}
  }else if(side){ // bag on the left; bed, passenger and buttons on the right
    size(Math.max(26,Math.min((W-204)/8.75,(H-8)/(rows+1.75))),.95);x0=16;bedL=x0+cw+12;const R=W-bedL;
    Object.assign(bar.style,{left:bedL+'px',width:R+'px',top:0});bh=bar.offsetHeight;by=H-bh-6;bar.style.top=by+'px';sy=8;bedH=Math.max(120,by-sy-10);
    mw=Math.min(R*.36,(bedH-14)/2.27);mx=W-mw;my=sy+8;bx=bedL+4;bw=R-mw-12;wornAt={left:bedL+4+'px',width:R-4+'px',top:sy+bedH-36+'px'}
  }else{ // upright phone: everything has to fit on one screen, so nothing needs scrolling
    Object.assign(bar.style,{left:0,width:W+'px'});bh=bar.offsetHeight;
    const fit=bed=>(H-bh-14-bed)/(rows+1.95),mB=Math.min(66,W*.17),a=Math.min(W/8.75,54,fit(Math.max(128,H*.3))),b=Math.min((W-mB-8)/8.75,fit(Math.max(92,H*.2))),beside=b>a*1.03;
    size(Math.max(22,beside?b:a),.98);x0=beside?(W-cw-mB-8)/2:(W-cw)/2;by=lid+ch+.29*U;bar.style.top=by+'px';sy=by+bh+12;bedH=Math.max(beside?88:124,H-sy);
    if(beside){mw=mB;mx=x0+cw+8;my=lid+ch-mw*2.27;bx=4;bw=W-8}
    else{mw=Math.min(W*.25,(bedH-14)/2.27);mx=W-mw;my=sy+8;bx=2;bw=W-mw-12}
    wornAt={left:0,width:bw+4+'px',top:sy+bedH-42+'px'}
  }
  stage.style.setProperty('--u',U+'px');
  for(const e of[bagEl,$('#top')])Object.assign(e.style,{left:x0+'px',top:lid+'px',width:cw+'px',height:ch+'px'});
  Object.assign(meEl.style,{left:mx+'px',top:my+'px',width:mw+'px'});
  Object.assign(bedEl.style,{left:bedL+'px',top:sy-(wide?0:4)+'px',height:bedH+(side?0:30)+'px'});
  const tall=side?Math.max(lid+ch+6,by+bh):sy+bedH;stage.style.height=tall+'px';
  document.documentElement.classList.toggle('fit',!wide&&tall<=H+1);
  if(bagEl._r!==rows+S.trip+TRIP.bag){bagEl._r=rows+S.trip+TRIP.bag;const k=$('#case');k.setAttribute('viewBox',`0 0 868 ${rows*100+68}`);k.innerHTML=dye(still(draw(casePlan(rows),63)))}
  Object.assign($('#win').style,{left:x0+cw+.05*U+'px',top:.1*U+'px',width:4.1*U+'px'});
  Object.assign($('#kg').style,{left:x0+cw/2+'px',top:lid-(wide?.62:.46)*U+'px'});
  Object.assign($('#worn').style,wornAt);
  geo={wide,bag:{x:x0+pad,y:lid+pad},me:{x:mx,y:my,w:mw,h:mw*2.27},bed:{x:bx,y:sy+(wide?18:10),w:bw,h:bedH-(wide?30:16)-(!wide&&worn?42:0)},rows};
}
function layBed(){
  const ids=S.order.filter(id=>S.at[id]?.w==='bed'&&id!==drag?.id),{x,y,w,h}=geo.bed;let best;
  if(!geo.wide){const tall=id=>turn(id,S.at[id].rot).h;ids.sort((a,b)=>tall(b)-tall(a))} // like heights share a row, so everything is drawn bigger
  for(let s=geo.wide?.86:.9;s>=.3;s-=.03){const gap=(geo.wide?.2:.16)*U,lines=[[]];let lw=0,H=0,ok=true;
    for(const id of ids){const b=turn(id,S.at[id].rot),bw=b.w*U*s;if(bw>w){ok=false;break}
      if(lw+bw>w&&lines.at(-1).length){lines.push([]);lw=0}lines.at(-1).push([id,bw,b.h*U*s]);lw+=bw+gap}
    H=lines.reduce((a,l)=>a+Math.max(0,...l.map(i=>i[2]))+gap,-gap);best={s,lines,gap};if(ok&&H<=h)break}
  let yy=y;for(const l of best.lines){const lh=Math.max(0,...l.map(i=>i[2])),lw=l.reduce((a,i)=>a+i[1]+best.gap,-best.gap);let xx=x+(w-lw)/2;
    for(const[id,bw,bh]of l){put(id,xx,yy+(lh-bh)/2,S.at[id].rot,best.s,id==='pouch'?2:3);xx+=bw+best.gap}yy+=lh+best.gap}
}
function render(){
  const j=judge(S),phone=innerWidth<960;if(phone)drawRules(j);measure();layBed();
  for(const id in S.at){const p=S.at[id],e=els[id]||make(id);
    if(id===drag?.id)continue;
    if(p.w==='bag')put(id,geo.bag.x+p.c*U,geo.bag.y+p.r*U,p.rot,1,id==='pouch'?2:3);
    if(p.w==='me')put(id,geo.me.x+geo.me.w/2-turn(id,p.rot).w*U*.15,geo.me.y+geo.me.h*.4,p.rot,.3,1);
    e.classList.toggle('worn',p.w==='me');e.classList.toggle('in',p.w==='bag'||(p.w==='pouch'&&S.at.pouch.w==='bag'));e.tabIndex=p.w==='me'?-1:0;
    e.setAttribute('aria-label',nameOf(id)+', '+tagsOf(id));}
  if(S.at.pouch&&drag?.id!=='pouch')riders(els.pouch._,S.at.pouch);
  const c=$('#cat');c.hidden=!S.cat;if(S.cat)Object.assign(c.style,{left:geo.bag.x+S.cat.c*U+'px',top:geo.bag.y+S.cat.r*U+'px'});
  for(const id in els)if(!S.at[id]){els[id].remove();delete els[id]}
  $('#meSvg').setAttribute('class',Object.keys(S.at).filter(i=>S.at[i].w==='me').join(' ')+(j.every(x=>!x||!x.length)?' happy':'')+(dozing?' doze':''));
  const w=Object.keys(S.at).filter(i=>S.at[i].w==='me');
  $('#worn').innerHTML=w.map(i=>{const b=TURNS[i][0];return`<button type="button" data-fr="dot" data-off="${i}" title="${nameOf(i)}" aria-label="${t().out(nameOf(i))}"><svg viewBox="0 0 ${b.w*100} ${b.h*100}" aria-hidden="true">${still(art(i))}</svg><b aria-hidden="true">×</b></button>`}).join('');
  $('#cells').style.setProperty('--rows',geo.rows);
  $('#cells').innerHTML=ruleAt('full')?j[ruleAt('full')].map(k=>{const[r,c]=k.split(',');return`<i style="left:${c*U}px;top:${r*U}px"><svg viewBox="0 0 100 100">${AIR[(r*3+c)%4]}</svg></i>`}).join(''):'';
  const kg=weigh(S),lim=rule('kg',S.level),bal=rule('bal',S.level),k1=x=>x.toLocaleString(lang,{minimumFractionDigits:1}),two=bal&&sides(S);$('#kg').hidden=!lim&&!bal;$('#kg').classList.toggle('over',!!(lim&&kg>lim[1])||!!(bal&&Math.abs(kgOf(two[0]-two[1]))>bal[1]));
  $('#kg>span').innerHTML=lim?`<span>${t().weight}</span> <b>${k1(kg)}</b> / ${k1(lim[1]).replace(/[.,]0$/,'')} kg${bal?` (${k1(two[0])} + ${k1(two[1])})`:''}`:bal?`<span>${more().sides}</span> <b>${k1(two[0])}</b> / <b>${k1(two[1])}</b> kg`:'';
  askMe(j);if(!phone)drawRules(j);frames();mood();const done=j.every(x=>!x||!x.length);$('#zip').classList.toggle('ready',done);
  if(done&&!shown.done){say(t().all,1)}shown.done=done;
  $('#undo').disabled=!past.length;
}
function askMe(j){ // the passenger offers the way out, because "everything" and "7 kg" sound impossible together
  const T=t().ask,e=$('#ask'),d=drag?.live?drag.id:null;let m='';
  if(d){if(usable(d,S.level))m=T[ITEMS[d].wear?2:3]}
  else if(S.trip!=='you'){j=j||judge(S);const kgR=ruleAt('kg'),onR=ruleAt('on'),worn=Object.keys(S.at).filter(i=>S.at[i].w==='me').length,mx=rule('max',S.level)?.[1]??9;if(S.level>=TRIP.wear&&!busy&&((kgR&&j[kgR].length)||(onR&&j[onR].length)||(!worn&&worn<mx&&Object.keys(S.at).some(i=>ITEMS[i].wear&&S.at[i].w==='bed'))))m=tale().ask}
  else if(S.level>=5&&!busy){j=j||judge(S);const wet=S.level>=9&&(j[9].length||Object.keys(S.at).some(i=>ITEMS[i].liquid&&S.at[i].w==='bed'));const worn=Object.keys(S.at).some(i=>ITEMS[i].wear&&S.at[i].w==='me'),spare=Object.keys(S.at).some(i=>ITEMS[i].wear&&S.at[i].w==='bed'&&!(i==='shoes'&&S.level>=6));if(j[5].length||(spare&&!worn))m=T[0];else if(wet&&S.at.shampoo.w!=='me')m=T[1]}
  e.hidden=!m;if(m){$('#ask span').textContent=m;const W=stage.clientWidth,mid=geo.me.x+geo.me.w/2;e.style.top=geo.me.y+geo.me.h*.6+'px';const w=e.offsetWidth;e.style.left=Math.max(0,Math.min(W-w,mid-w/2))+'px';frame(e,3)}
  meEl.classList.toggle('offer',!!m);
}
function riders(o,p){for(const id in S.at){const q=S.at[id];if(q.w!=='pouch'||id===drag?.id)continue;put(id,o.x+q.c*U*o.s,o.y+q.r*U*o.s,q.rot,o.s,(+els.pouch.style.zIndex||2)+1)}}
function drawRules(j){
  const L=S.level,bad=[];for(let i=L;i>=1;i--)if(j[i]?.length)bad.push(i);
  const cur=focusRule&&focusRule<=L?focusRule:L;
  const chips=$('#chips');if(chips.children.length!==LAST)chips.innerHTML=Array.from({length:LAST},(_,i)=>`<button type="button" data-fr="dot" data-rule="${i+1}">${i+1}</button>`).join('');
  [...chips.children].forEach((b,k)=>{const i=k+1;b.className=(i>L?'later':j[i]?.length?'bad':'good')+(i===cur?' cur':'');b.disabled=i>L;b.setAttribute('aria-label',t().rule+' '+i)});
  const box=$('#cards'),order=[];for(let i=L;i>=1;i--)order.push(i);
  const tag=lang+S.trip+(S.n||'');if(+box.dataset.l!==L||box.dataset.g!==tag){box.dataset.l=L;box.dataset.g=tag;
    box.innerHTML=order.map(i=>{const W=says(i),R=i===1&&L>=TRIP.wear?t().rule1b:[W.h,W.p,W.pen],old=S.trip==='you'&&i<=2&&L>i,p=R[1].replace(/~(.+?)~/,old?`<s>$1</s>`:'$1');
      return`<article data-fr="paper" data-rule="${i}"><i class="tape"></i><div class="no"><svg viewBox="0 0 42 42">${RING[i%3]}</svg>${i}</div><div><h2>${R[0]}</h2><p><span>${p} </span>${R[2]&&(S.trip!=='you'||i>2||old)?`<em class="pen">${R[2]}</em>`:''}</p></div><svg class="mk" viewBox="0 0 30 30" aria-hidden="true"><g class="my">${MARK.ok}</g><g class="mn">${MARK.no}</g></svg></article>`}).join('')}
  for(const a of box.children){const i=+a.dataset.rule;a.className=(j[i]?.length?'bad':'good')+(i===cur?' cur':'')+(i===L||TRIP.daily?' new':'')}
  post();if(S.level>=2)$('#guard').style.top=guardTop()-$('#app').getBoundingClientRect().top-scrollY+'px';
  // Too many notices for this window? Put the settled ones away behind their numbers.
  const R=$('#rules'),day=TRIP.daily?'today ':'';R.className=day;if(innerWidth>=960){const room=()=>innerHeight-box.getBoundingClientRect().top-10-($("#guard").hidden?0:Math.max(0,innerHeight-(guardTop()-scrollY))-65),over=()=>{box.style.maxHeight=room()+'px';return box.scrollHeight>box.clientHeight+1};
    if(over()&&!day){R.className='dense';if(over())R.className='dense solo';over()}}else{box.style.maxHeight='';fitCard()}
  frames();
}
function fitCard(){ // on a phone the notice keeps one height, so the bag never jumps; long ones get smaller print
  const a=$('#cards .cur');for(const x of $('#cards').children){x.style.removeProperty('--p');x.classList.remove('nopen')}if(!a||TRIP.daily)return;
  const b=a.querySelector('.no+div'),room=()=>(sideways()?innerHeight-$('#cards').getBoundingClientRect().top-8:a.clientHeight)-parseFloat(getComputedStyle(a).paddingTop)*2;
  const shrink=lo=>{for(let p=14.5;p>=lo;p-=.5){a.style.setProperty('--p',p+'px');if(b.offsetHeight<=room())return true}};
  if(!shrink(12.5)){a.classList.add('nopen');shrink(11)}}
function frames(){document.querySelectorAll('[data-fr]').forEach(frame)}
/* the day goes by while you pack */
const DAY=[,['#f8c74f','#9fd6e2'],['#f8c74f','#a6d9e0'],['#f9c556','#b5dcd8'],['#f8bf5a','#d3dcc0'],['#f6b661','#f3d59a'],['#f3aa6b','#f6b782'],['#eda27c','#e8928a'],['#e3a08f','#a77fa6'],['#d6a0a2','#5f5a93'],['#c9a3b3','#2f3566']];
function mood(){const r=document.documentElement,L=span(),[w,k]=DAY[L];r.style.setProperty('--wall',w);r.style.setProperty('--sky',k);r.style.setProperty('--d',L);r.classList.toggle('night',L>=8);r.classList.toggle('wilt',L>=5);JAZZ.level=S.trip==='you'?S.level:TRIP.daily?4+TRIP.daily%7:Math.min(10,2+Math.round(S.level*1.3));JAZZ.tune(TRIP.who||S.trip)}
const tagsOf=id=>{const i=ITEMS[id],g=t().tags;return[i.liquid&&g.liquid,i.elec&&g.elec,i.soft?g.soft:g.hard,i.kg.toLocaleString(lang)+' kg',i.opt&&g.opt].filter(Boolean).join(', ')};
function say(m,ok){clearTimeout(msgT);plate.textContent=m;plate.className=ok?'ok':'loud';msgT=setTimeout(()=>{plate.className='';plate.textContent=t().how},4200)}
function describe(id){clearTimeout(msgT);plate.className='';plate.textContent=nameOf(id)+' · '+tagsOf(id)}
function save(){try{localStorage[KEY]=JSON.stringify({S,lang,mute,BOOK})}catch{}}
function remember(){past.push(copy(S.at));if(past.length>60)past.shift()}
function commit(){clearHint();save();render()}
function toBed(id){S.at[id]={w:'bed',rot:S.at[id]?.rot||0};S.order=S.order.filter(x=>x!==id).concat(id)}

/* ---------- finding a spot ---------- */
function hits(id,p){ // things in the case under a placement; null if it can't go there
  const R=rowsAt(S.level),cs=cellsOf(id,p),own=new Set(cs.map(x=>x.join()));
  if(cs.some(([r,c])=>r<0||c<0||r>=R||c>=COLS))return null;
  if(S.cat&&CATCELLS.some(([r,c])=>own.has((r+S.cat.r)+','+(c+S.cat.c))))return null;
  return Object.keys(S.at).filter(o=>o!==id&&S.at[o].w==='bag'&&cellsOf(o,S.at[o]).some(x=>own.has(x.join())));
}
function pouchHits(id,p){
  const P=turn('pouch',S.at.pouch.rot),cs=cellsOf(id,p),own=new Set(cs.map(x=>x.join()));
  if(cs.some(([r,c])=>r<0||c<0||r>=P.h||c>=P.w))return null;
  return Object.keys(S.at).filter(o=>o!==id&&S.at[o].w==='pouch'&&cellsOf(o,S.at[o]).some(x=>own.has(x.join())));
}
function near(id,rot,fx,fy,test){ // best placement around fractional column fx, row fy
  let best=null;
  for(let r=Math.floor(fy)-1;r<=fy+2;r++)for(let c=Math.floor(fx)-1;c<=fx+2;c++){
    const d=Math.hypot(r-fy,c-fx),h=test(id,{r,c,rot});if(!h||d>1.35)continue;
    const cost=d+(h.length?(d<.55?.5:9):0);if(!best||cost<best.cost)best={r,c,rot,out:h,cost}}
  return best&&best.cost<5?best:null;
}
function aim(){
  const{id,x,y,rot}=drag,b=turn(id,rot),cx=x+b.w*U/2,cy=y+b.h*U/2;
  if(ITEMS[id].liquid&&S.at.pouch&&S.at.pouch.w!=='me'){const o=els.pouch._,P=turn('pouch',o.rot),s=U*o.s;
    if(cx>o.x-6&&cy>o.y-6&&cx<o.x+P.w*s+6&&cy<o.y+P.h*s+6){
      const h=near(id,rot,(cx-o.x)/s-b.w/2,(cy-o.y)/s-b.h/2,pouchHits);if(h)return{w:'pouch',...h,px:o.x+h.c*s,py:o.y+h.r*s,s:o.s}}}
  const m=geo.me;const on=(px,py)=>px>m.x-8&&px<m.x+m.w+8&&py>m.y&&py<m.y+m.h;if(on(cx,cy)||(drag.touch&&on(drag.px,drag.py-U*.4)))return{w:'me'}; // a finger on the passenger counts, wherever the thing was picked up
  const gx=geo.bag.x,gy=geo.bag.y;
  if(cx>gx-.6*U&&cx<gx+(COLS+.6)*U&&cy>gy-.6*U&&cy<gy+(geo.rows+.6)*U){
    const h=near(id,rot,(x-gx)/U,(y-gy)/U,hits);return h?{w:'bag',...h,px:gx+h.c*U,py:gy+h.r*U,s:1}:{w:'none'}}
  return{w:'bed'};
}
function showGhost(g){
  for(const o in els)els[o].classList.remove('bump');stage.classList.toggle('overme',g?.w==='me');
  if(!g||!g.px){ghost.toggleAttribute('hidden',true);return}
  const b=turn(drag.id,g.rot);ghost.toggleAttribute('hidden',false);ghost.setAttribute('viewBox',`0 0 ${b.w} ${b.h}`);
  Object.assign(ghost.style,{left:g.px+'px',top:g.py+'px',width:b.w*U*g.s+'px',height:b.h*U*g.s+'px'});
  ghost.classList.toggle('swap',g.out.length>0);ghost.innerHTML=b.cells.map(([r,c])=>`<rect x="${c+.04}" y="${r+.04}" width=".92" height=".92" rx=".12"/>`).join('');
  g.out.forEach(o=>els[o].classList.add('bump'));
}
function drop(id,g,rot){
  if(g.w==='none'){sfx.no();return false}
  if(g.w==='me'&&!usable(id,S.level)){say(TRIP.daily?more().nowear:id===TRIP.nouse?t().noglobe:S.level<TRIP.wear&&(ITEMS[id].wear||(TRIP.use&&ITEMS[id].liquid))?t().early:t().nowear(nameOf(id)));sfx.no();return false}
  began();remember();(g.out||[]).forEach(toBed);
  if(g.w==='bed'){S.at[id]={w:'bed',rot};S.order.includes(id)||S.order.push(id);sfx.bed()}
  else if(g.w==='me'){S.at[id]={w:'me',rot:0};sfx.wear(id);meEl.classList.remove('hop');void meEl.offsetWidth;meEl.classList.add('hop')}
  else{S.at[id]={w:g.w,r:g.r,c:g.c,rot:g.rot};sfx.drop(id);const e=els[id],c=ITEMS[id].soft?'plop':'clunk';e.classList.remove('plop','clunk');void e.offsetWidth;e.classList.add(c)}
  return true;
}
function rotatePouchLoad(k=1){for(const id in S.at){const q=S.at[id];if(q.w!=='pouch')continue;
  for(let i=0;i<k;i++){const h=turn('pouch',S.at.pouch.rot+i).h,b=turn(id,q.rot);[q.r,q.c]=[q.c,h-q.r-b.h];q.rot++}}}
function spin(id){ // turn in place
  const p=S.at[id],b=turn(id,p.rot),n=turn(id,p.rot+1),before=copy(S.at);let ok=true;
  if(p.w==='bed'){if(id==='pouch')rotatePouchLoad();p.rot++}
  else{const test=p.w==='pouch'?pouchHits:hits,cy=p.r+b.h/2-n.h/2,cx=p.c+b.w/2-n.w/2;let best=null;
    for(let r=Math.floor(cy)-1;r<=cy+1.5;r++)for(let c=Math.floor(cx)-1;c<=cx+1.5;c++){const h=test(id,{r,c,rot:p.rot+1}),d=Math.hypot(r-cy,c-cx);if(h&&!h.length&&d<1.5&&(!best||d<best.d))best={r,c,d}}
    if(best){if(id==='pouch')rotatePouchLoad();Object.assign(p,{r:best.r,c:best.c,rot:p.rot+1})}else ok=false}
  if(!ok){say(t().turned);sfx.no();shake(els[id]);return}
  past.push(before);sfx.turn();commit();
}
function shake(e){e.classList.remove('shake');void e.offsetWidth;e.classList.add('shake')}

/* ---------- pointer ---------- */
const at=e=>{const b=stage.getBoundingClientRect();return[e.clientX-b.left,e.clientY-b.top]};
const grab=e=>e.target.closest?.('.piece')||(e.pointerType==='touch'&&!e.target.closest('button')?closest(e.clientX,e.clientY):null);
function closest(X,Y){let best=null,d=20;for(const id in els){if(S.at[id]?.w==='me')continue;const b=els[id].firstChild.getBoundingClientRect(),q=Math.hypot(Math.max(b.left-X,0,X-b.right),Math.max(b.top-Y,0,Y-b.bottom));if(q>0&&q<d){d=q;best=els[id]}}return best} // a finger may land just beside a small thing
/* iPhones ignore touch-action on drawings, so the page is told directly not to scroll. */
stage.addEventListener('touchstart',e=>{if(e.cancelable&&(drag||e.target.closest('.piece')))e.preventDefault()},{passive:false});
document.addEventListener('touchmove',e=>{if(e.cancelable&&(drag||(document.documentElement.classList.contains('fit')&&!e.target.closest('#home,#board,#end'))))e.preventDefault()},{passive:false});
stage.addEventListener('pointerdown',e=>{
  const el=grab(e);if(!el||busy||drag||e.button)return;e.preventDefault();el.focus({preventScroll:true});
  const id=el.dataset.id,[x,y]=at(e),o=el._;
  drag={id,pid:e.pointerId,sx:x,sy:y,ox:(x-o.x)/o.s,oy:(y-o.y)/o.s,rot:S.at[id].rot,y0:e.clientY,live:false,touch:e.pointerType==='touch',px:x,py:y,turned:0};describe(id);
});
function move(){ // place the held piece under the pointer
  const lift=drag.touch?U*.9:0;drag.x=drag.px-drag.ox;drag.y=drag.py-drag.oy-lift;
  put(drag.id,drag.x,drag.y,drag.rot,1,50);if(drag.id==='pouch')riders(els.pouch._);showGhost(drag.g=aim());
}
addEventListener('pointermove',e=>{
  if(!drag||e.pointerId!==drag.pid)return;[drag.px,drag.py]=at(e);drag.e={clientX:e.clientX,clientY:e.clientY};
  if(!drag.live){if(Math.hypot(drag.px-drag.sx,drag.py-drag.sy)<6)return;drag.live=true;els[drag.id].classList.remove('arrive');els[drag.id].classList.add('held');stage.classList.add('dragging');clearHint(1);sfx.pick();askMe()}
  move();
});
setInterval(()=>{ // carry the page along when a piece is held near the screen edge
  if(!drag?.live||!drag.e||document.documentElement.classList.contains('fit'))return;const y=drag.e.clientY,d=y<70?-9:y>innerHeight-50&&y>drag.y0+12?9:0,b=scrollY;if(!d)return;scrollBy(0,d);if(scrollY!==b){[drag.px,drag.py]=at(drag.e);move()}
},16);
function heldTurn(){if(!drag?.live)return;const n=turn(drag.id,drag.rot+1);if(drag.id==='pouch'){rotatePouchLoad();S.at.pouch.rot++}drag.rot++;drag.turned++;drag.ox=n.w*U/2;drag.oy=n.h*U/2;sfx.turn();move()}
function release(e,cancel){
  if(!drag||e.pointerId!==drag.pid)return;const d=drag;drag=null;showGhost();els[d.id].classList.remove('held');stage.classList.remove('dragging','overme');
  if(!d.live){if(!cancel)spin(d.id);return}
  const load=d.id==='pouch'&&d.turned;
  if(load){S.at.pouch.rot-=d.turned;rotatePouchLoad(((-d.turned%4)+4)%4)} // put the pouch back as it was, so undo is exact
  if(!cancel){const keep=copy(S.at),ok=drop(d.id,d.g||{w:'none'},d.rot);
    if(ok&&load){S.at.pouch.rot=keep.pouch.rot;rotatePouchLoad(d.turned);S.at.pouch.rot=d.rot}}
  commit();
}
addEventListener('pointerup',e=>release(e));addEventListener('pointercancel',e=>release(e,true));
addEventListener('pointerdown',e=>{if(drag?.live&&e.pointerId!==drag.pid)heldTurn()});
addEventListener('contextmenu',e=>{if(drag||e.target.closest('#layer')){e.preventDefault();heldTurn()}});
addEventListener('wheel',e=>{if(drag?.live){e.preventDefault();if(Date.now()-(drag.w||0)>160){drag.w=Date.now();heldTurn()}}},{passive:false});
layer.addEventListener('pointerover',e=>{const p=e.target.closest('.piece');if(p&&!drag&&e.pointerType==='mouse'&&!plate.className)describe(p.dataset.id)});
$('#cat').addEventListener('click',()=>{const c=$('#cat');c.classList.add('peek');setTimeout(()=>c.classList.remove('peek'),1300);const G=guest();say((G==='cat'?t().cat:more()[G])[catNo%4]);const n=catNo++%4;G==='cat'?n===2?sfx.meow():sfx.mrrp():P(G==='lobster'?'umbrella':'turn')});
let purrAt=0;$('#cat').addEventListener('pointerenter',()=>{if(Date.now()-purrAt>3200&&JAZZ.ac&&!drag&&guest()==='cat'){purrAt=Date.now();P('purr',{g:1.2})}});
/* ---------- the passenger watches what you're doing, or nods off ---------- */
let dozing=false,idle=Date.now(),lookT=0;
addEventListener('pointermove',e=>{idle=Date.now();if(dozing){dozing=false;$('#meSvg').classList.remove('doze')}if(lookT||calm)return;lookT=requestAnimationFrame(()=>{lookT=0;for(const l of document.querySelectorAll('#guard .look,#agent .look')){const q=l.ownerSVGElement.getBoundingClientRect(),X=e.clientX-q.left-q.width/2,Y=e.clientY-q.top-q.height*.5,D=Math.hypot(X,Y)||1,K=Math.min(1,D/160);l.style.transform=`translate(${X/D*5*K}px,${Y/D*5*K}px)`}const l=$('#meSvg .look');if(!l)return;const b=meEl.getBoundingClientRect(),dx=e.clientX-b.left-b.width/2,dy=e.clientY-b.top-b.height*.2,h=Math.hypot(dx,dy)||1,k=Math.min(1,h/160);l.style.transform=`translate(${dx/h*6*k}px,${dy/h*6*k}px)`})});
let beat=0;setInterval(()=>{if(calm||document.hidden)return;beat++;const turnTo=(e,n)=>{if(e){e.classList.remove('k1','k2');if(n)e.classList.add('k'+n)}};
  for(const e of layer.querySelectorAll('.held,.hinted'))turnTo(e,beat%3);if(beat%2===0){turnTo($('#cat'),beat/2%3);turnTo($('#meArt'),(beat/2+1)%3);turnTo($('#guard'),beat/2%3);turnTo($('#agent'),beat/2%3);turnTo($('#logo'),(beat/2+2)%3)}
  if(!dozing&&Date.now()-idle>25000&&$('#end').hidden){dozing=true;$('#meSvg').classList.add('doze')}},190);


/* ---------- keyboard ---------- */
addEventListener('pointerdown',()=>stage.classList.remove('keys'),true);
addEventListener('keydown',e=>{
  if(!$('#home').hidden)return;
  if(!drag)stage.classList.add('keys');
  if(drag?.live){if(/^(r| )$/i.test(e.key)){e.preventDefault();heldTurn()}return}
  if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='z'){e.preventDefault();undo();return}
  const el=document.activeElement?.closest?.('.piece');if(!el||busy)return;const id=el.dataset.id,p=S.at[id],k=e.key;
  const step={ArrowUp:[-1,0],ArrowDown:[1,0],ArrowLeft:[0,-1],ArrowRight:[0,1]}[k];
  if(/^r$/i.test(k)){e.preventDefault();spin(id)}
  else if(/^w$/i.test(k)){e.preventDefault();if(drop(id,{w:'me'},0))commit()}
  else if((k==='Backspace'||k==='Delete')&&p.w!=='bed'){e.preventDefault();remember();toBed(id);commit()}
  else if((k==='Enter'||k===' ')&&p.w==='bed'){e.preventDefault();
    if(ITEMS[id].liquid&&S.at.pouch){const P=turn('pouch',S.at.pouch.rot);for(let r=0;r<P.h;r++)for(let c=0;c<P.w;c++){const h=pouchHits(id,{r,c,rot:p.rot});if(h&&!h.length){drop(id,{w:'pouch',r,c,rot:p.rot});commit();return}}}
    for(let r=0;r<rowsAt(S.level);r++)for(let c=0;c<COLS;c++){const h=hits(id,{r,c,rot:p.rot});if(h&&!h.length){drop(id,{w:'bag',r,c,rot:p.rot});commit();return}}
    sfx.no();shake(el)}
  else if(k==='Enter'||k===' ')e.preventDefault();
  else if(step&&p.w!=='bed'){e.preventDefault();const test=p.w==='pouch'?pouchHits:hits;
    for(let n=1;n<COLS;n++){const q={r:p.r+step[0]*n,c:p.c+step[1]*n,rot:p.rot},h=test(id,q);if(h&&!h.length){drop(id,{w:p.w,...q},p.rot);commit();return}}sfx.no()}
});

/* ---------- hints: a real solver, keeping as much of your packing as it can ---------- */
function clearHint(soft){if(!hintFor)return;hintFor=null;$('#tip').toggleAttribute('hidden',true);meEl.classList.remove('want');for(const i in els)els[i].classList.remove('hinted');if(!soft)shown.done=false}
function fallback(){ // checked in advance for every spot the cat can choose
  if(TRIP.daily)return copy(TRIP.sol);
  if(S.trip!=='you'){const x=SOLS[S.trip],v=(x[S.cat?S.cat.r+','+S.cat.c:'-']||{})[S.level];return v?socks(decode(IDS.filter(i=>ITEMS[i].from<=S.level&&!ITEMS[i].opt),v)):null}
  if(!S.cat)return null;const o=decode(IDS.filter(i=>!ITEMS[i].opt),SOLVED[S.cat.r+','+S.cat.c]);
  for(const id in o)if(!S.at[id])delete o[id];return socks(o)}
function socks(o){ // fill what's left with the loose bits, if this rule wants no gaps
  if(!ruleAt('full'))return o;const s={level:S.level,cat:S.cat,at:o},m=topMap(s),k=IDS.filter(i=>ITEMS[i].opt);let n=0;for(let r=0;r<rowsAt(S.level);r++)for(let c=0;c<COLS;c++)if(!m[r+','+c]&&k[n])o[k[n++]]={w:'bag',r,c,rot:0};return o}
function plan(){
  const mine={};for(const id in S.at)if(S.at[id].w!=='bed'&&!ITEMS[id].opt)mine[id]=S.at[id];
  const j=judge(S),bad=new Set(j.flatMap((x,i)=>x&&i!==ruleAt('full')?x:[])),keys=Object.keys(mine),tries=[keys.filter(k=>!bad.has(k)&&!((k==='globe'||k==='ball')&&bad.size))];
  const end=Date.now()+900,base=tries[0];
  for(const k of base)tries.push(base.filter(x=>x!==k));
  for(let i=0;i<base.length;i++)for(let q=i+1;q<base.length;q++)tries.push(base.filter((_,n)=>n!==i&&n!==q));
  for(const T of tries){if(Date.now()>end)break;const k={};T.forEach(x=>k[x]=mine[x]);const s=solve(S.level,S.cat,k,6000);if(s)return s}
  return fallback()||solve(S.level,S.cat,{},2e6);
}
const same=(id,a,b)=>a.w===b.w&&(a.w==='me'||a.w==='bed'||cellsOf(id,a).map(x=>x.join()).sort().join(' ')===cellsOf(id,b).map(x=>x.join()).sort().join(' '));
function hint(){
  if(busy||S.end)return;clearHint();if(passes(S)){say(t().good,1);return}
  const sol=plan();if(!sol){say(t().noidea);return}
  // Socks: any will do, so match the squares that need one.
  if(ruleAt('full')){const want=Object.keys(sol).filter(i=>ITEMS[i].opt).map(i=>sol[i]),socks=IDS.filter(i=>ITEMS[i].opt),free=new Set(socks);socks.forEach(i=>delete sol[i]);
    const rest=want.filter(w=>{const m=[...free].find(i=>S.at[i].w==='bag'&&S.at[i].r===w.r&&S.at[i].c===w.c);if(m){sol[m]=S.at[m];free.delete(m)}return!m});
    for(const w of rest){const m=[...free][0];sol[m]=w;free.delete(m)}for(const i of free)sol[i]={w:'bed',rot:0}}
  const diff=Object.keys(S.at).filter(id=>sol[id]&&!same(id,S.at[id],sol[id])),rank=id=>sol[id].w==='me'?0:id==='pouch'?1:sol[id].w==='pouch'?2:ITEMS[id].opt?9:5-area(id)/9;
  diff.sort((a,b)=>rank(a)-rank(b));const id=diff[0];if(!id){say(t().noidea);return}
  S.hints++;if(S.trip==='you')tally('hint',S.level);save();const g=sol[id];hintFor=id;els[id].classList.remove('arrive');els[id].classList.add('hinted');sfx.pick();
  if(g.w==='me'){meEl.classList.add('want');say((ITEMS[id].wear?t().wear:t().use)(nameOf(id)),1);return}
  if(g.w==='bed'){say(t().out(nameOf(id)),1);return}
  const b=turn(id,g.rot),o=g.w==='pouch'?els.pouch._:{x:geo.bag.x,y:geo.bag.y,s:1},tip=$('#tip');say(t().place(nameOf(id)),1);
  tip.toggleAttribute('hidden',false);tip.setAttribute('viewBox',`0 0 ${b.w} ${b.h}`);Object.assign(tip.style,{left:o.x+g.c*U*o.s+'px',top:o.y+g.r*U*o.s+'px',width:b.w*U*o.s+'px',height:b.h*U*o.s+'px'});
  tip.innerHTML=b.cells.map(([r,c])=>`<rect x="${c+.06}" y="${r+.06}" width=".88" height=".88" rx=".12"/>`).join('');
}

/* ---------- the conveyor, the X-ray of what you really packed, and whoever is on shift ---------- */
const AG={},agentArt=n=>AG[n]??=draw(AGENTS[n],200+n),guest=()=>rule('block')?.[1]||'cat';
const dye=s=>{const[a,b,c]=TRIP.bag||[];return a?s.replaceAll(C.teal,a).replaceAll(C.dteal,b).replaceAll('#2fa3a0',c):s};
function xray(){ // same drawings, printed the way a scanner sees them: cloth orange, hard things green, electronics blue
  const R=rowsAt(S.level),tone=id=>id==='cat'?['#ff9d3c','#7a3300']:ITEMS[id].elec?['#4d8df0','#0c2a66']:ITEMS[id].soft||ITEMS[id].liquid?['#ffab4f','#8a4200']:['#5fc46d','#0f4a22'];
  const tint=(g,id)=>{const[a,b]=tone(id);return still(g).replace(/<path fill="url[^>]*>/g,'').replace(/fill="(#[0-9a-f]+)"/gi,(m,c)=>`fill="${c.toLowerCase()===INK?b:a}" fill-opacity="${c.toLowerCase()===INK?.95:.42}"`)};
  const B=inBag(S),put=(id,r,c,rot)=>{const h=ITEMS[id].shape.length*100,w=ITEMS[id].shape[0].length*100,b=turn(id,rot);return`<g transform="translate(${(c+b.w/2)*100} ${(r+b.h/2)*100}) rotate(${rot%4*90}) translate(${-w/2} ${-h/2})">${tint(art(id),id)}</g>`};
  let o='';for(const id of Object.keys(B).sort((a,b)=>(b==='pouch')-(a==='pouch'))){const p=S.at[id],q=p.w==='pouch'?S.at.pouch:{r:0,c:0};o+=put(id,p.r+q.r,p.c+q.c,p.rot)}
  if(S.cat)o+=`<g transform="translate(${S.cat.c*100} ${S.cat.r*100})">${tint(draw(GUESTS[guest()],40).replace(/<g class="open">[\s\S]*?<\/g>/,''),'cat')}${guest()!=='cat'?'':'<path d="M70 150L150 150M85 138L92 162M103 136L109 164M121 138L127 162M150 150L172 134M150 150L172 166" stroke="#fff" stroke-width="7" stroke-linecap="round"/>'}</g>`; // lunch
  return`<svg x="388" y="254" width="224" height="154" viewBox="-20 -20 840 ${R*100+40}">${o}</svg>`;
}
let skip=null;
async function ride(next){ // next = the rule being delivered, 0 = nobody left to stop you
  const who=next&&agentOf(next),box=$('#scan'),T=t(),narrow=innerWidth/innerHeight<.95;let hurry=calm;const quick=S.trip==='you'?1:.6,w=ms=>hurry?Promise.resolve():new Promise(r=>{const i=setTimeout(done,ms*quick);function done(){clearTimeout(i);skip=null;r()}skip=()=>{hurry=true;box.classList.add('now');done()}});
  $('#hall').setAttribute('viewBox',(top=>narrow?`240 ${top} 520 ${640-top}`:`0 ${top} 1000 ${640-top}`)({4:-78,15:-92,22:-96}[who]??-36));
  $('#hall').innerHTML=still(draw(HALLPLAN,101))+still(draw(BELTPLAN,102))+`<g id="rolls">${still(draw(ROLLPLAN,103))}</g><g id="ride" style="transform:translate(-3000px,0);transition:none"><g transform="translate(0 316) scale(.27)">${dye(still(draw(lidPlan,64)))}<g transform="translate(300 170) rotate(-12 125 60) scale(1.3)">${still(draw(STAMPPLAN,66))}</g></g></g><g class="flap">${still(draw(flap(326),105))}</g><g class="flap">${still(draw(flap(640),106))}</g>${next?`<g id="agent" data-who="${who}">${agentArt(who)}</g>`:''}${still(draw(SCANPLAN,104))}<rect x="386" y="252" width="228" height="158" fill="#eaf6ef"/><g id="ray">${xray()}</g><g id="beam"><rect x="386" y="252" width="9" height="158" fill="#d23a24"/></g><circle id="lamp" cx="500" cy="204" r="13" fill="#ff3b1f" stroke="${INK}" stroke-width="5"/>`;
  if(next){const Q=says(next),R=[Q.h,Q.p],A=[0,Q.line,Q.reply];$('#order .no').innerHTML=`<svg viewBox="0 0 42 42">${RING[next%3]}</svg>${next}`;$('#orderT').textContent=R[0];$('#order p').textContent=R[1].replace(/~/g,'');$('#speech span').textContent=A[1];$('#reply span').textContent=A[2]}
  box.className=hurry?'now':'';box.hidden=false;frames();
  const k=$('#hall').getScreenCTM().a,half=innerWidth/2/k,from=500-half-260,out=500+half+30,bag=$('#ride');bag.style.transform=`translate(${from}px,0)`;bag.getBoundingClientRect();bag.style.transition='';
  $('#speech').style.translate='';if(next){const top={3:-46,4:-68,5:66,8:-32,9:-24,12:12,15:-74,17:8,22:-80}[who]??-16,m=$('#hall').getScreenCTM(),b=$('#speech').getBoundingClientRect();$('#speech').style.translate='0 '+Math.max(0,m.f+top*m.d-b.bottom-12)+'px'} // keep the bubble by the mouth it belongs to

  const slide=(x,ms)=>{const r=$('#ride');r.style.transitionDuration=ms*quick+'ms';r.style.transform=`translate(${x}px,0)`};
  await w(380);box.classList.add('rolling');if(!hurry)P('belt');slide(383,Math.min(1700,(383-from)*1.7));await w(Math.min(1700,(383-from)*1.7));box.classList.remove('rolling');box.classList.add('seen');if(!hurry)P('scan',{rate:1});await w(1050);
  box.classList.add('rolling');if(!hurry)P('belt');slide(out,Math.min(1900,(out-383)*1.7));
  if(!next){await w(1300);return()=>{box.hidden=true}}
  await w(420);box.classList.add('told');P('turn');P('agent'+who,{at:.25});frames();$('#reply').focus({preventScroll:true});
  setTimeout(()=>box.classList.remove('rolling'),hurry?0:1500);
  await new Promise(r=>{skip=r});skip=null;sfx.pick();box.classList.remove('now');box.classList.add('off');
  return async()=>{await wait(400);box.hidden=true}
}
$('#scan').addEventListener('click',()=>skip?.());
addEventListener('keydown',e=>{if(!$('#scan').hidden&&$('#home').hidden&&$('#board').hidden&&/^(Enter| |Escape)$/.test(e.key)){e.preventDefault();if(!e.repeat)skip?.()}});
function post(){ // the agent stays to watch
  const g=$('#guard'),on=S.level>=2&&!TRIP.daily;g.hidden=!on;$('#poster').hidden=on;if(!on)return;
  const n=agentOf(S.level);if(+g.dataset.n!==n){g.dataset.n=n;g.innerHTML=`<svg viewBox="0 -60 240 300">${agentArt(n)}</svg>`}
}
const guardTop=()=>bedEl.getBoundingClientRect().top+scrollY-GUARDH,GUARDH=235;

/* ---------- zipping up, and what happens next ---------- */
function catSpot(){ // straight onto the softest thing you own
  const m=topMap(S);let best=[];
  for(let r=0;r<4;r++)for(let c=0;c<COLS-1;c++){let v=Math.random()*.5;const under=new Set();
    for(const[a,b]of CATCELLS){const o=m[(a+r)+','+(b+c)];if(o){under.add(o);v+=ITEMS[o].wear&&ITEMS[o].soft?3:o==='laptop'?1:0}}
    best.push([v-under.size,r,c])}
  best.sort((a,b)=>b[0]-a[0]);return{r:best[0][1],c:best[0][2]};
}
async function zip(){
  if(busy||S.end)return;busy=true;clearHint();began();const j=judge(S),bad=[];for(let i=S.level;i>=1;i--)if(j[i]?.length)bad.push(i);
  S.log=(S.log||[]).concat(Array.from({length:S.level},(_,i)=>j[i+1]?.length?0:1).join('')).slice(-40);
  if(bad.length){S.fails++;save();bagEl.classList.add('burst');sfx.no();const i=bad[0];focusRule=i;drawRules(j);say(says(i).fail);
    const c=$(`#cards [data-rule="${i}"]`);shake(c);c.scrollIntoView({block:'nearest',behavior:calm?'auto':'smooth'});$('#meSvg').classList.add('sad');
    for(const id of j[i])if(els[id])shake(els[id]);
    await wait(900);bagEl.classList.remove('burst');$('#meSvg').classList.remove('sad');busy=false;return}
  const snag=S.level%3===0;focusRule=0;stage.classList.add('closing');bagEl.classList.toggle('snag',snag);bagEl.classList.add('shut');await wait(430);sfx.shut();await wait(110);bagEl.classList.add('zipped');sfx.zip(snag);await wait(snag?620:760);if(snag){$('#meSvg').classList.add('sad');await wait(840);$('#meSvg').classList.remove('sad')}
  bagEl.classList.add('stamped');sfx.stamp();await wait(720);
  const last=S.level===LAST;if(last){S.end=1;prize();save()}
  const scene=ride(last?0:S.level+1);await wait(430);bagEl.classList.remove('zipped','shut','stamped');stage.classList.remove('closing');const leave=await scene;
  if(last){leave();finish(true);busy=false;return}
  leave();S.level++;focusRule=S.level;past=[];
  const now=TRIP.rules[S.level-1][0];if(now==='rows')for(const id in S.at)if(S.at[id].w==='bag'&&cellsOf(id,S.at[id]).some(([r])=>r>=rowsAt(S.level)))toBed(id);
  for(const id of IDS)if(ITEMS[id].from===S.level)S.order.push(id);
  arrive(S.at,S.level);
  bagEl.classList.remove('shut','stamped');stage.classList.remove('closing');shown.done=false;
  for(const id of IDS)if(ITEMS[id].from===S.level){const e=els[id]||make(id);e.style.transition='none';render();e.style.setProperty('--dl',Math.random()*.25+'s');e.classList.add('arrive')}
  if(now==='block'){const q=TRIP.spots&&TRIP.spots[Math.random()*TRIP.spots.length|0].split(',').map(Number),p=q?{r:q[0],c:q[1]}:catSpot();S.cat=p;for(const id in S.at)if(S.at[id].w==='bag'&&cellsOf(id,S.at[id]).some(([r,c])=>r>=p.r&&r<p.r+2&&c>=p.c&&c<p.c+2))toBed(id);if(guest()==='cat')setTimeout(sfx.meow,350)}
  if(S.trip==='you')tally('rule',S.level);save();render();sfx.ding();if(scrollY>0)scrollTo({top:0,behavior:calm?'auto':'smooth'});$('#cards').scrollTop=0;clearTimeout(msgT);plate.className='';plate.textContent=t().how;
  await wait(30);for(const id in els)els[id].style.transition='';busy=false;askMe();
}
const clock=ms=>{const s=Math.round(ms/1000);return Math.floor(s/60)+':'+String(s%60).padStart(2,'0')};
/* ---------- the result, as a picture to share ---------- */
let shot=null;
const tiles=()=>{ // the daily bag is the same for everyone, so its picture must not show how it was packed
  const L=squares().split('\n').map(r=>r==='…'?null:[...r]),h=Math.min(74,360/L.length),x0=381-(5*h*1.25-h*.25)/2,y0=525-(L.length*h)/2;
  return L.map((r,i)=>r?r.map((s,k)=>k<5?`<g transform="translate(${n1(x0+k*h*1.25)} ${n1(y0+i*h+h*.06)}) scale(${h*.0088})">${still(draw(both(s==='🟩'?C.green:C.red,box(2,2,96,96,14),7),130+i*5+k))}</g>`:'').join(''):`<text x="381" y="${n1(y0+i*h+h*.6)}" text-anchor="middle" font-size="${n1(h*.8)}" fill="${INK}">…</text>`).join('')};
async function picture(won){
  const T=t().pic,n=1080,worn=Object.keys(S.at).filter(i=>S.at[i].w==='me'),k=still;
  const show=worn.map(i=>`.g.${i}`).join(','),css=`.t1,.t2{visibility:hidden}.g,.lids,.m0,.m1,.m2,.open{display:none}${show?show+'{display:inline}':''}.${won?'m2':'m1'}{display:inline}`;
  const svg=`<svg xmlns="http://www.w3.org/2000/svg" width="${n}" height="${n}" viewBox="0 0 ${n} ${n}"><style>${css}</style><defs>${$('#grain').outerHTML}</defs><rect width="${n}" height="${n}" fill="#f8c74f"/>${k(draw([pencil('#ffffff30',30,30,520,220,8,34,.1),pencil('#ffffff28',560,240,490,300,9,34,.1),pencil('#8a4a0014',40,640,560,260,8,34,.1)],74))}
<g transform="translate(46 40) scale(1.3)">${k(draw(TITLEPLAN,62))}</g>
<g transform="translate(738 196) scale(1.46)">${k(draw(person().plan,50))}</g>
${k(draw([both('#3b3346','44,300! 372,294! 716,298! 720,520! 716,752! 370,756! 42,750! z',9)],120))}<rect x="64" y="318" width="634" height="414" fill="#eaf6ef"/>${TRIP.daily&&won?tiles():`<g transform="translate(64 318) scale(${634/224} ${414/154}) translate(-388 -254)">${xray()}</g>`}
<rect y="968" width="${n}" height="112" fill="${INK}"/>${k(draw([L('0,966 300,970 600,964 1080,968',9)],121))}</svg>`;
  const img=new Image(),url=URL.createObjectURL(new Blob([svg],{type:'image/svg+xml'}));
  await new Promise((r,x)=>{img.onload=r;img.onerror=x;img.src=url});
  const c=document.createElement('canvas');c.width=c.height=n;const g=c.getContext('2d',{willReadFrequently:true});g.drawImage(img,0,0,n,n);URL.revokeObjectURL(url);
  await Promise.all(['700 60px "Barlow Condensed"','500 30px "Shantell Sans"','700 30px "Shantell Sans"'].map(f=>document.fonts.load(f,'aşğİ')));
  const pen='"Shantell Sans","Comic Sans MS",cursive',sign='"Barlow Condensed","Arial Narrow",sans-serif';
  const put=(s,x,y,size,font,color,max,w=700,al='left')=>{let z=size;do{g.font=`${w} ${z}px ${font}`;z-=2}while(g.measureText(s).width>max&&z>14);g.fillStyle=color;g.textAlign=al;g.fillText(s,x,y)};
  put(TRIP.daily&&won?more().sawDay:T.saw,58,272,38,pen,INK,560);put(gotText(won),54,850,104,sign,INK,650);
  put(T.line(clock(S.ms),S.fails,worn.length).slice(0,2).join(' · '),58,900,29,pen,'#1d4fa3',660);put(T.line(clock(S.ms),S.fails,worn.length)[2]||(S.trip==='you'?t().pyj:''),58,941,29,pen,'#1d4fa3',660);
  g.save();g.translate(470,684);g.rotate(-.1);g.font=`700 80px ${sign}`;const m=g.measureText(stampText(won)).width;g.globalAlpha=.9;g.strokeStyle=g.fillStyle='#c93420';g.lineWidth=9;g.strokeRect(-m/2-26,-50,m+52,97);g.textAlign='center';g.fillText(stampText(won),0,27);g.restore();
  put(T.dare,54,1040,42,pen,'#f9bd3a',430);put('playonebag.pages.dev'+(TRIP.daily&&won?(lang==='tr'?'/tr/':'/')+'?bag='+S.n:lang==='tr'?'/tr':''),n-54,1040,42,pen,'#fff',520,700,'right');
  return new Promise(r=>c.toBlob(r,'image/png'));
}
async function drawPicture(won){
  const T=t().pic,b=$('#save'),i=$('#picI'),w=$('#picW'),mine=shot={};b.disabled=true;i.hidden=true;w.hidden=false;w.textContent=T.busy;b.querySelector('span').textContent=T.save;i.alt=T.alt+': '+[gotText(won),...T.line(clock(S.ms),S.fails,Object.keys(S.at).filter(q=>S.at[q].w==='me').length)].filter(Boolean).join(', ');
  try{const blob=await picture(won);if(shot!==mine)return;if(!blob)throw 0;mine.file=new File([blob],'one-bag.png',{type:'image/png'});i.src=mine.url=URL.createObjectURL(blob);i.hidden=false;w.hidden=true;b.disabled=false}catch{if(shot===mine){$('#pic').hidden=true;b.hidden=true}}
}
$('#save').onclick=async()=>{const f=shot?.file;if(!f)return;const text=$('#share').textContent;
  try{if(navigator.canShare?.({files:[f]})){await navigator.share({files:[f],text});return}}catch(e){if(e.name==='AbortError')return}
  const a=document.createElement('a');a.href=shot.url;a.download='one-bag.png';a.click();$('#save>span').textContent=t().pic.saved};
/* ---------- which rule people reach: one plain number per rule, nothing about who ---------- */
function tally(e,n=0){if(!/(^|\.)playonebag\.pages\.dev$/.test(location.hostname)||navigator.webdriver||/(^|; )notrack=1(;|$)/.test(document.cookie))return;S.told=S.told||{};const k=e+n;if(S.told[k])return;S.told[k]=1;save();try{fetch('/hit',{method:'POST',keepalive:true,headers:{'content-type':'application/json'},body:JSON.stringify({e,n})}).catch(()=>{})}catch{}}
/* ---------- stars, streaks and who is next ---------- */
const person=()=>PEOPLE[TRIP.who||S.trip],gotText=won=>TRIP.daily?more().daily+' '+S.n:more().got(S.level,LAST,won),stampText=won=>won?(TRIP.daily?more().dStamp:S.trip==='pilot'?tale().stamp:t().pic.stamp(true)):t().pic.stamp(false);
function began(){const k=Object.keys(TRIPS).indexOf(S.trip);TRIP.daily?tally('day',1):k?tally('trip',k):tally('rule',1)}
function prize(){const m=[1,+!S.fails,+!S.hints];
  if(TRIP.daily){const d=BOOK.day;if(!S.old&&!(d.last>=S.n)){d.run=d.last===S.n-1?(d.run||0)+1:1;d.best=Math.max(d.best||0,d.run);d.last=S.n;d.total=(d.total||0)+1;d.m=m}}
  else BOOK.done[S.trip]=(BOOK.done[S.trip]||[0,0,0]).map((x,i)=>x|m[i])}
const squares=()=>{const l=S.log||[],n=l.length>6?[...l.slice(0,3),null,...l.slice(-2)]:l;return n.map(r=>r?[...r].map(x=>+x?'🟩':'🟥').join(''):'…').join('\n')}; // one row per zip, one square per rule: gives nothing away
const site=()=>/\.pages\.dev$/.test(location.hostname)?'https://playonebag.pages.dev/'+(lang==='tr'?'tr/':''):'';
const stars=m=>`<span class="marks3" role="img" aria-label="${m.filter(Boolean).length} / 3">${m.map(x=>STAR[+!!x]).join('')}</span>`;
function finish(won){
  const T=t(),M=more(),day=TRIP.daily,you=S.trip==='you',w=Object.keys(S.at).filter(i=>S.at[i].w==='me').length;$('#end').hidden=false;$('#end').className=won?'won':'lost';
  const word=!won?T.lose:day?M.dWin:tale().word||T.win;$('#flap').innerHTML=[...word].map((c,i)=>`<b style="--i:${i}">${c}</b>`).join('');$('#flap').setAttribute('aria-label',word);
  $('#endT').textContent=!won?T.loseT(S.level):day?S.old?M.dOldT(S.n):M.dWinT:tale().winT||T.winT;$('#endP').textContent=!won?(S.cat&&guest()==='cat'?T.loseP:T.losePn):day?S.old?M.dOldP:M.dWinP(BOOK.day.run||1):you?T.winP:tale().win;$('#endS').innerHTML=won?stars([1,!S.fails,!S.hints]):'';$('#endS').title=M.marks.join(', ');
  $('#pic').hidden=false;$('#save').hidden=/claude/.test(location.hostname);drawPicture(won);const k=Object.keys(TRIPS).indexOf(S.trip);if(day){if(won)tally('day',2)}else if(k){if(won)tally('pack',k)}else tally(won?'won':'left',S.level);
  for(const k of['copy','retry','back'])$('#'+k+'>span').textContent=T[k];$('#next>span').textContent=M[won?'next':'board'];$('#back').hidden=won;$('#retry').hidden=!won;const who=TALES[lang][TRIP.who||S.trip].name;
  $('#grid').hidden=!(day&&won);$('#grid').textContent=day&&won?squares():'';
  $('#share').textContent=(day&&won?M.shareDay(S.n,clock(S.ms),S.hints)+'\n'+squares()+(site()?'\n'+site()+'?bag='+S.n:''):you?T.share(S.level,clock(S.ms),won):won?M.shareWin(who,clock(S.ms)):M.shareLose(who,S.level,LAST))+(day&&won?'':/\.pages\.dev$/.test(location.hostname)?' playonebag.pages.dev'+(lang==='tr'?'/tr':''):'');$('#maker').textContent=T.maker;$('#maker').href='https://adayasar.pages.dev/'+(lang==='tr'?'tr/':'');
  JAZZ.stop();if(won){P('ding',{at:.5,rate:1});if(!day&&S.trip!=='pilot')P('no',{at:1.9,g:.7});if(S.trip==='pilot')P('plane',{at:1.6})}else P('plane');frames();
  $('#endT').focus();
}
/* The departures board: everyone who still needs a hand. */
const midway=k=>k===S.trip&&!S.end?S:BOOK.saves[k];
function board(){
  const T=t(),M=more(),el=$('#board'),left=allDone(),d=BOOK.day,n=today(),doneDay=d.last===n,run=d.last>=n-1?d.run:0;
  $('#boardT').textContent=M.boardT;$('#boardP').textContent=M.boardP;$('#stay>span').textContent=M.give;$('#stay').hidden=!!S.end||!!TRIP.daily;$('#close>span').textContent=M.close;$('#legend').innerHTML=M.marks.map(x=>`<span>${STAR[1]}${x}</span>`).join('');
  const face=k=>`<svg class="face" viewBox="${PEOPLE[k].crop}" aria-hidden="true">${still(draw(PEOPLE[k].plan,50))}</svg>`;
  $('#daily').innerHTML=`<div class="cal"><small>${M.dailyNo(n)}</small><b>${new Date().getDate()}</b></div><div><h3>${M.daily}</h3><p>${doneDay?M.dailyDone:M.dailyP}</p></div>${run?`<em>${doneDay&&d.m?stars(d.m):''}<span>${M.streak(run)}</span></em>`:''}`;
  $('#rows').innerHTML=['you','snow','astro','kid','chef','nana','cats','magic','vamp','pilot'].map(k=>{const A=TALES[lang][k],lock=k==='pilot'&&left>0,m=BOOK.done[k],s=midway(k),N=TRIPS[k].rules.length;
    return`<button type="button" data-go="${k}" class="${lock?'lock':''}${k===S.trip?' cur':''}"${lock?' aria-disabled="true"':''}>${face(k)}<span class="nm"><b>${lock?'???':A.name}</b><i>${lock?M.st.lock:A.to}</i></span><span class="st">${m?stars(m):lock?'':`<i>${s&&s.level>1?M.st.mid(s.level,N):M.st.new}</i>`}<small>${lock?'':M.flight+' '+A.no}</small></span></button>`}).join('');
  el.hidden=false;frames();$('#close').focus({preventScroll:true});
}
function shutBoard(){$('#board').hidden=true}
const settle=f=>{if(!busy)return f();skip?.();setTimeout(()=>settle(f),50)}; // someone left in the middle of the conveyor: hurry it along, then go
/* ---------- the front door ---------- */
function home(first){
  const M=more(),H=$('#home'),d=BOOK.day,n=today(),run=d.last>=n-1?d.run:0,on=S.end?0:S.level>1&&!TRIP.daily||S.ms>4000,row=(a,b)=>a+(b?`<small>${b}</small>`:'');
  if(!$('#queue').children.length){$('#homeLogo').innerHTML=`<svg viewBox="4 6 390 108" role="img" aria-label="One Bag">${draw(TITLEPLAN,62)}</svg>`;
    const one=['snow','nana','you','vamp','kid','chef','astro','cats','magic','pilot'].map((k,i)=>{const[a,b]=TRIPS[k].bag||[C.teal,C.dteal];return`<div><svg class="who" viewBox="-6 -12 232 526">${still(draw(PEOPLE[k].plan,50))}</svg><svg class="own" viewBox="0 0 154 134">${still(draw(CASEPLAN,140+i)).replaceAll(C.teal,a).replaceAll(C.dteal,b)}</svg></div>`}).join('');$('#queue').innerHTML=one+one+one;
    $('.belt').innerHTML=`<svg viewBox="0 0 1600 64" preserveAspectRatio="none">${still(draw([both('#5b5468','-20,12! 400,9 900,13 1620,10! 1620,80! -20,80! z',7),L('-20,34 500,31 1100,35 1620,32',4,'#8d85a0'),...Array.from({length:27},(_,i)=>L(`${20+i*60},46 ${44+i*60},45`,5,'#8d85a0'))],150))}</svg>`}
  $('#tag').textContent=M.tag;$('#goPlay>span').innerHTML=S.end?row(M.next):on?row(M.cont,TRIP.daily?M.daily:M.at(TALES[lang][S.trip].name,S.level,LAST)):row(M.play);
  $('#goDaily>span').innerHTML=row(M.daily,d.last===n?M.dailyDone:run?M.streak(run):M.dailyNo(n));const done=Object.values(BOOK.done);$('#goBoard>span').innerHTML=row(M.board,M.count(done.length,done.flat().filter(Boolean).length));$('#goHow>span').innerHTML=row(M.how);
  $('#howP h2').textContent=M.how;$('#howP ol').innerHTML=M.howL.map(x=>`<li>${x}</li>`).join('');$('#howB').textContent=M.back;
  $('#homeLang').textContent=t().lang;$('#homeLang').lang=lang==='en'?'tr':'en';const b=$('#homeSound');b.innerHTML=$('#soundB').innerHTML;b.dataset.s=mute;b.setAttribute('aria-label',t().sounds[mute]);b.title=t().sounds[mute];
  if(H.hidden){$('#howP').hidden=true;$('#menu').hidden=false;H.hidden=false;H.scrollTop=0;for(const e of $('#app').children)if(e!==H)e.inert=true;if(first!==1)$('#goPlay').focus({preventScroll:true})}frames()}
function leaveHome(){$('#home').hidden=true;for(const e of $('#app').children)e.inert=false}
function how(x){$('#howP').hidden=!x;$('#menu').hidden=!!x;frames();(x?$('#howP h2'):$('#goHow')).focus({preventScroll:true})}
function travel(k,n){ // put this bag aside and pick up another
  if(k===S.trip&&!S.end&&(k!=='daily'||S.n===(n||today()))){shutBoard();if(busy)return;$('#end').hidden=true;hearing();return}
  if(busy){settle(()=>travel(k,n));return}
  clearHint();if(!S.end)BOOK.saves[S.trip]=S;else delete BOOK.saves[S.trip];
  const o=BOOK.saves[k];delete BOOK.saves[k];S=o&&valid(o)&&!o.end&&(k!=='daily'||o.n===(n||today()))?o:fresh(k,n);if(n&&n!==today())S.old=1;load();shutBoard()}
function load(){past=[];focusRule=0;shown={};layer.textContent='';els={};bagEl.className='';stage.classList.remove('closing','live');$('#end').hidden=true;$('#chips').textContent='';catNo=0;dress();words();hearing();save();render();requestAnimationFrame(()=>requestAnimationFrame(()=>stage.classList.add('live')));if(scrollY)scrollTo(0,0)}
function dress(){ // the right person, the right lodger, the right suitcase
  const k=TRIP.who||S.trip;if($('#meArt').dataset.k!==k){$('#meArt').dataset.k=k;$('#meArt').innerHTML=`<svg id="meSvg" viewBox="-6 -12 232 526" aria-hidden="true">${draw(PEOPLE[k].plan,50)}</svg>`}
  $('#cat').innerHTML=`<svg viewBox="0 0 200 200">${draw(GUESTS[guest()],40)}</svg>`;const G=guest(),nm=G==='cat'?t().names.cat:more().who[G];$('#cat').setAttribute('aria-label',nm);$('#cat').title=nm;
  const lid=(p,s,x='')=>`<svg viewBox="0 0 868 568" preserveAspectRatio="none">${dye(still(draw(p,s)))}${x}</svg>`,z='<rect x="17" y="17" width="834" height="534" rx="46" pathLength="1" ',key=TRIP.bag+'';if(dress.bag===key)return;dress.bag=key;
  $('.lid .in').innerHTML=lid(liningPlan,65);$('.lid .out').innerHTML=lid(lidPlan,64,`<mask id="zm" maskUnits="userSpaceOnUse" x="0" y="0" width="868" height="568">${z}class="m" fill="none"/></mask><rect class="z" mask="url(#zm)" x="17" y="17" width="834" height="534" rx="46"/>`).replace('<mask','<g id="teeth"><mask').replace('</svg>','</g></svg>')+`<div id="stamp"><svg viewBox="0 0 250 126">${still(draw(STAMPPLAN,66))}</svg></div>`;
}
function undo(){if(!past.length||busy)return;S.at=past.pop();sfx.turn();commit()}
function restart(){clearHint();const o=S.old;S=fresh(S.trip,S.n||today());if(o)S.old=1;load()}
function words(){
  document.documentElement.lang=lang;for(const e of document.querySelectorAll('[data-t]'))e.textContent=t()[e.dataset.t];$('#boardB').textContent=more().board;for(const e of document.querySelectorAll('.mt'))e.textContent=more().menu;
  $('#sub').textContent=TRIP.daily?`${more().daily}, ${more().dailyNo(S.n)}`:S.trip==='you'?t().sub:[tale().name,more().flight+' '+tale().no,tale().to].join(' · ');
  for(const e of document.querySelectorAll('[data-a]')){e.setAttribute('aria-label',t()[e.dataset.a]);e.title=t()[e.dataset.a]}
  $('#langB').innerHTML=`<span class="long">${t().lang}</span><span class="short">${lang==='en'?'TR':'EN'}</span>`;$('#langB').lang=lang==='en'?'tr':'en';$('#langB').setAttribute('aria-label',t().lang);const b=$('#soundB');b.dataset.s=mute;b.setAttribute('aria-label',t().sounds[mute]);b.title=t().sounds[mute];plate.className='';plate.textContent=t().how;
}
for(const b of document.querySelectorAll('[data-menu]'))b.addEventListener('click',e=>{e.stopPropagation();if(!drag)home()});
$('#goPlay').onclick=()=>{leaveHome();if(S.end){settle(board);return}if(!$('#board').hidden)shutBoard();if(!busy)$('#end').hidden=true;hearing();sfx.pick();frames()};
$('#goDaily').onclick=()=>{leaveHome();travel('daily')};$('#goBoard').onclick=()=>{leaveHome();board()};$('#goHow').onclick=()=>how(1);$('#howB').onclick=()=>how(0);
$('#homeSound').onclick=()=>{$('#soundB').onclick();home()};$('#homeLang').onclick=()=>{$('#langB').onclick();home()};
$('#zip').onclick=zip;$('#hint').onclick=hint;$('#undo').onclick=undo;
let sure=0;$('#again').onclick=()=>{if(busy)return;if(Date.now()-sure<4000){sure=0;restart()}else{sure=Date.now();say(t().reset)}};
$('#stay').onclick=()=>{shutBoard();settle(()=>{if(!S.end)finish(false)})};$('#boardB').onclick=()=>{if(!busy)board()};$('#next').onclick=board;$('#close').onclick=shutBoard;$('#daily').onclick=()=>travel('daily');
$('#rows').onclick=e=>{const b=e.target.closest('[data-go]');if(!b)return;if(b.classList.contains('lock')){b.querySelector('.nm i').textContent=more().lockT(allDone());shake(b);sfx.no();return}sfx.pick();travel(b.dataset.go)};
addEventListener('keydown',e=>{if(e.key!=='Escape')return;if(!$('#home').hidden){if(!$('#howP').hidden)how(0)}else if(!$('#board').hidden)shutBoard()});$('#retry').onclick=restart;$('#back').onclick=()=>{$('#end').hidden=true;hearing()};
$('#copy').onclick=async()=>{try{await navigator.clipboard.writeText($('#share').textContent);$('#copy>span').textContent=t().copied}catch{getSelection().selectAllChildren($('#share'))}};
$('#soundB').onclick=()=>{mute=(mute+1)%3;hearing();words();save();say(t().sounds[mute],1);sfx.pick()};$('#langB').onclick=()=>{lang=lang==='en'?'tr':'en';words();dress();save();if(!$('#board').hidden)board();if(!$('#end').hidden)finish(!!S.end);render()};
$('#worn').onclick=e=>{const b=e.target.closest('[data-off]');if(b&&!busy){remember();toBed(b.dataset.off);sfx.bed();commit()}};
$('#rules').addEventListener('click',e=>{const b=e.target.closest('[data-rule]');if(b&&!b.disabled){focusRule=+b.dataset.rule;drawRules(judge(S))}});
setInterval(()=>{const n=Date.now();if(S&&!S.end&&$('#end').hidden&&$('#board').hidden&&$('#home').hidden&&!document.hidden&&n-tick<3000)S.ms+=n-tick;tick=n},1000);
addEventListener('pagehide',()=>S&&save());
function studio(){ // draw everything once
  const r=dice(9),specks=(n,c,a,m)=>Array.from({length:n},()=>`<circle cx="${n1(r()*160)}" cy="${n1(r()*160)}" r="${n1(.4+r()**3*m)}" fill="${c}" opacity="${n1(a*(.4+r()*.6))}"/>`).join('');
  document.body.insertAdjacentHTML('beforeend',`<svg width="0" height="0" style="position:absolute" aria-hidden="true"><pattern id="grain" width="160" height="160" patternUnits="userSpaceOnUse">${specks(150,'#fff',.6,2.4)}${specks(60,'#2a1a2e',.3,1.6)}</pattern><pattern id="copy" width="160" height="160" patternUnits="userSpaceOnUse">${specks(46,'#2a1a2e',.35,1)}</pattern></svg>`);
  document.head.insertAdjacentHTML('beforeend',`<style>${ALL.filter(i=>ITEMS[i].wear||i==='shampoo'||i==='tooth'||i==='sun').map(i=>`#meSvg.${i} .g.${i}`).join()}{display:inline!important}</style>`);
  $('#logo').innerHTML=`<svg viewBox="4 6 390 108" aria-hidden="true">${draw(TITLEPLAN,62)}</svg>`;$('#win').innerHTML=`<svg viewBox="-12 0 390 404">${still(draw(WINDOWPLAN,60))}</svg>`;$('#poster').innerHTML=`<svg viewBox="0 -10 205 270">${still(draw(POSTERPLAN,61))}</svg>`;
  $('#undo').innerHTML=`<svg viewBox="0 0 30 30" aria-hidden="true">${still(draw([L('12,5! 4,13 12,21!',4),L('5,13 18,12 26,18 22,26 13,27',4)],70))}</svg>`;
  const spk=L('4,11! 9,11! 16,4! 16,26! 9,19! 4,19! z',3.500);$('#soundB').innerHTML=`<svg viewBox="0 0 34 30" aria-hidden="true">${still(draw([spk,raw('<g class="s0">'),L('22,22! 22,7! 31,5! 31,19!',3),L('22,22 19,24 18,21 22,20',4),L('31,19 28,21 27,18 31,17',4),raw('</g><g class="s1">'),L('21,10 24,15 21,20',3.500),L('26,7 30,15 26,23',3.500),raw('</g><g class="s2">'),L('22,11 31,20',3.500),L('31,11 22,20',3.500),raw('</g>')],71))}</svg>`;
  $('#bed').innerHTML=`<svg viewBox="0 0 2400 24" preserveAspectRatio="none">${still(draw([F('#fffdf4','0,4 300,1 600,5 900,2 1200,4 1500,1 1800,5 2100,2 2400,4! 2400,22! 1800,20 1200,23 600,20 0,22! z',[0,0]),L('0,22 300,20 600,22 900,20 1200,23 1500,20 1800,22 2100,20 2400,22',3)],72))}</svg>`;
  const url=x=>`url("data:image/svg+xml,${encodeURIComponent(x)}")`,root=document.documentElement.style;root.setProperty('--quilt',url(quilt()));
  root.setProperty('--strike',url(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 11" preserveAspectRatio="none">${still(draw([L('1,6 60,4 130,7 199,4',3,'#1d4fa3'),L('8,8 90,7 190,8',2,'#1d4fa3')],73))}</svg>`));
  document.body.style.backgroundImage=url(`<svg xmlns="http://www.w3.org/2000/svg" width="700" height="500" viewBox="0 0 700 500">${still(draw([pencil('#ffffff26',20,30,300,190,9,26,.1),pencil('#ffffff1e',360,20,320,210,10,24,.1),pencil('#8a4a0010',60,270,330,200,9,26,.1),pencil('#ffffff22',420,280,260,190,8,28,.1)],74))}</svg>`);
}
const STAR=['#ffffff00',C.yel].map((c,i)=>`<svg class="star" viewBox="0 0 40 40" aria-hidden="true">${still(draw([both(c,'20,3! 25,15! 38,16! 28,24! 32,37! 20,29! 8,37! 12,24! 2,16! 15,15! z',3,[1,1])],95+i)).replaceAll(INK,i?INK:'currentColor')}</svg>`);
const AIR=[1,2,3,4].map(i=>still(draw([pencil('#d23a2499',10,10,80,80,7,5,.4)],80+i))),RING=[1,2,3].map(i=>still(draw([L('24,3 8,7 3,22 10,37 26,39 38,29 38,12 24,4 14,6',2.600,'currentColor')],90+i)).replace(/<path/g,'<path style="fill:currentColor"'));
function start(d){
  let o=d?.S?d:null;if(!o)try{o=JSON.parse(localStorage[KEY])}catch{}
  if(o){lang=o.lang==='tr'?'tr':'en';mute=o.mute===true?2:+o.mute||0}else if(/^tr/.test(navigator.language))lang='tr';
  if(/^\/tr(\/|$)/.test(location.pathname))lang='tr';
  if(o?.BOOK)BOOK={saves:{},done:{},day:{},...o.BOOK};if(o?.S?.end&&!o.S.trip){BOOK.done.you??=[1,+!o.S.fails,+!o.S.hints]}
  S=valid(o?.S)&&!o.S.end?o.S:fresh(TRIPS[o?.S?.trip]?o.S.trip:'you');studio();dress();hearing();words();render();
  home(1);const link=+new URLSearchParams(location.search).get('bag');if(link>=1&&link<=today()&&Number.isInteger(link)){leaveHome();travel('daily',link===today()?undefined:link);save()}if(location.search.includes('bag='))try{history.replaceState(null,'',location.pathname)}catch{} // a friend's link opens that day's bag
  let last=stage.clientWidth;const ro=new ResizeObserver(()=>{if(!drag&&stage.clientWidth!==last){last=stage.clientWidth;render()}});ro.observe(stage);
  addEventListener('resize',()=>drag||render());document.fonts?.ready.then(()=>drag||render());document.fonts?.addEventListener?.('loadingdone',()=>drag||busy||render());requestAnimationFrame(()=>requestAnimationFrame(()=>stage.classList.add('live')));
}
const hot=window.claude?.hot;hot?.snapshot?.(()=>({S,lang,mute,BOOK}));hot?.ready?hot.ready(start):start(hot?.data);
}
