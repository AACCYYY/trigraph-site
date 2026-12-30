/* One Bag: pure game logic (no DOM). Tested separately in Node. */
const COLS=8;
// shape: rows of the item in its unturned position. from: the rule it arrives with, set by useTrip.
const ITEMS={
  tees:    {shape:['##','##'],kg:.6,soft:1,wear:1},
  jeans:   {shape:['##','##','##'],kg:.9,soft:1,wear:1},
  shoes:   {shape:['##','##'],kg:1,wear:1},
  book:    {shape:['#','#'],kg:.8},
  umbrella:{shape:['####'],kg:.5},
  dryer:   {shape:['###','..#'],kg:.6,elec:1},
  shampoo: {shape:['#','#'],kg:.4,liquid:1},
  pouch:   {shape:['###','###'],kg:0,soft:1},
  tooth:   {shape:['##'],kg:.1,liquid:1,soft:1},
  sun:     {shape:['#'],kg:.2,liquid:1,soft:1},
  laptop:  {shape:['###','###'],kg:1.8,elec:1},
  jacket:  {shape:['###','###'],kg:1.1,soft:1,wear:1},
  globe:   {shape:['##','##'],kg:.8,liquid:1},
  borek:   {shape:['####','####'],kg:1.6},
  frame:   {shape:['##','##','##'],kg:.8},
  wool:    {shape:['##','##'],kg:.3,soft:1},
  slip:    {shape:['##'],kg:.3,soft:1,wear:1},
  cardi:   {shape:['###','##.'],kg:.6,soft:1,wear:1},
  thermos: {shape:['#','#','#'],kg:.7},
  pickles: {shape:['##','##'],kg:1.2},
  dino:    {shape:['##.','###'],kg:.6},
  rocks:   {shape:['##','##'],kg:2.4},
  teddy:   {shape:['##','##','##'],kg:.5,soft:1},
  rain:    {shape:['###','###'],kg:.7,soft:1,wear:1},
  boots:   {shape:['##','##'],kg:.9,wear:1},
  crayons: {shape:['##'],kg:.2},
  robot:   {shape:['.#','##','##'],kg:1.1,elec:1},
  coal:    {shape:['##'],kg:.6},
  broom:   {shape:['#####'],kg:.5},
  tophat:  {shape:['.##.','####'],kg:.4,wear:1},
  scarf:   {shape:['####'],kg:.3,soft:1,wear:1},
  carrots: {shape:['###'],kg:.3},
  cubes:   {shape:['##','#.'],kg:.5,liquid:1},
  pops:    {shape:['#','#'],kg:.2,liquid:1},
  ball:    {shape:['#'],kg:.3,liquid:1},
  fan:     {shape:['##','##','##'],kg:1.2,elec:1},
  baguette:{shape:['#####'],kg:.3,soft:1},
  cheese:  {shape:['##','##'],kg:1.5},
  pan:     {shape:['##','##','.#'],kg:1.6},
  whisk:   {shape:['#','#','#'],kg:.2},
  apron:   {shape:['##','##'],kg:.3,soft:1,wear:1},
  toque:   {shape:['##','##'],kg:.2,soft:1,wear:1},
  oil:     {shape:['#','#','#'],kg:.9,liquid:1},
  sauce:   {shape:['#','#'],kg:.5,liquid:1},
  cape:    {shape:['###','###'],kg:.9,soft:1,wear:1},
  candle:  {shape:['###','.#.'],kg:1.4},
  mirror:  {shape:['##','##','##'],kg:1.2},
  garlic:  {shape:['#'],kg:.1},
  juice:   {shape:['#','#'],kg:.5,liquid:1},
  helmet:  {shape:['###','###'],kg:1.5,wear:1},
  flag:    {shape:['##','#.','#.'],kg:.4},
  rock:    {shape:['##','#.'],kg:2.2},
  mboots:  {shape:['##','##'],kg:1,wear:1},
  gloves:  {shape:['##'],kg:.2,soft:1,wear:1},
  plant:   {shape:['#','#'],kg:.3},
  jet:     {shape:['##','##','##'],kg:2,elec:1},
  wand:    {shape:['####'],kg:.1},
  cards:   {shape:['##'],kg:.1},
  saw:     {shape:['####','##..'],kg:1.1},
  hanky:   {shape:['###','##.'],kg:.3,soft:1},
  half1:   {shape:['##','##'],kg:.9},
  half2:   {shape:['##','##'],kg:.9},
  trench:  {shape:['###','###','###'],kg:1,soft:1,wear:1},
  fedora:  {shape:['.#.','###'],kg:.2,soft:1,wear:1},
  fish:    {shape:['###'],kg:.4},
  laser:   {shape:['#','#'],kg:.1,elec:1},
  carton:  {shape:['###','###'],kg:.2},
  fakeid:  {shape:['##'],kg:.1},
  tie:     {shape:['#','#','#'],kg:.1,soft:1,wear:1},
  uniform: {shape:['###','###'],kg:1.2,soft:1,wear:1},
  pcap:    {shape:['.#.','###'],kg:.3,wear:1},
  manual:  {shape:['##','##','##'],kg:2.1},
  plane:   {shape:['.#.','###','.#.'],kg:.3},
  keys:    {shape:['#','#'],kg:.2},
  coffee:  {shape:['#','#'],kg:.4,liquid:1},
  headset: {shape:['##','##'],kg:.4,elec:1},
};
for(let i=1;i<=6;i++){ITEMS['sock'+i]={shape:['#'],kg:.1,soft:1,opt:1};ITEMS['nut'+i]={shape:['#'],kg:0,soft:1,opt:1}}
const ALL=Object.keys(ITEMS),CATCELLS=[[0,0],[0,1],[1,0],[1,1]],TURNS={};
for(const id of ALL){
  let c=[];ITEMS[id].shape.forEach((s,r)=>[...s].forEach((x,k)=>x==='#'&&c.push([r,k])));
  let h=ITEMS[id].shape.length,w=ITEMS[id].shape[0].length;TURNS[id]=[];
  for(let k=0;k<4;k++){
    TURNS[id].push({cells:c.slice().sort((a,b)=>a[0]-b[0]||a[1]-b[1]),h,w});
    c=c.map(([r,x])=>[x,h-1-r]);[h,w]=[w,h];
  }
}
let TRIP,IDS,LAST;
function useTrip(T){TRIP=T;IDS=[];for(const id of ALL)ITEMS[id].from=99;
  for(const k in T.items)for(const id of k==='sock'||k==='nut'?[1,2,3,4,5,6].map(i=>k+i):[k]){ITEMS[id].from=T.items[k];IDS.push(id)}
  LAST=T.rules.length;return T}
const rule=(kind,l=99)=>{let o=null;TRIP.rules.forEach((R,i)=>{if(i<l&&R[0]===kind)o=R});return o}; // the latest rule of a kind in force
const has=(what,id)=>Array.isArray(what)?what.includes(id):!!ITEMS[id]?.[what];
const rowsAt=l=>rule('rows',l)?.[1]||TRIP.rows;
const grounded=(id,l)=>TRIP.rules.some((R,i)=>i<l&&R[0]==='edge'&&R[3]&&has(R[1],id)); // has to travel in the bag
const usable=(id,l)=>l>=TRIP.wear&&!!(ITEMS[id].wear||(TRIP.use&&ITEMS[id].liquid&&id!==TRIP.nouse));
const turn=(id,rot)=>TURNS[id][((rot%4)+4)%4];
const area=id=>TURNS[id][0].cells.length;
const cellsOf=(id,p)=>turn(id,p.rot).cells.map(([r,c])=>[p.r+r,p.c+c]);
const kgOf=x=>Math.round(x*10)/10;

// Everything physically inside the case, as absolute cells. Pouch contents ride on the pouch.
function inBag(s){
  const o={};
  for(const id in s.at){const p=s.at[id];
    if(p.w==='bag')o[id]=cellsOf(id,p);
    else if(p.w==='pouch'&&s.at.pouch&&s.at.pouch.w==='bag')o[id]=cellsOf(id,p).map(([r,c])=>[r+s.at.pouch.r,c+s.at.pouch.c]);}
  return o;
}
function topMap(s,b=inBag(s)){ // which thing you would touch at each cell
  const m={};
  if(b.pouch)for(const[r,c]of b.pouch)m[r+','+c]='pouch';
  for(const id in b)if(id!=='pouch')for(const[r,c]of b[id])m[r+','+c]=id;
  if(s.cat)for(const[r,c]of CATCELLS)m[(s.cat.r+r)+','+(s.cat.c+c)]='cat';
  return m;
}
function touching(cells,m){
  const own=new Set(cells.map(x=>x.join())),t=new Set();
  for(const[r,c]of cells)for(const[a,b]of[[r-1,c],[r+1,c],[r,c-1],[r,c+1]]){
    const k=a+','+b;if(!own.has(k)&&m[k])t.add(m[k]);}
  return[...t];
}
const weigh=s=>kgOf(Object.keys(inBag(s)).reduce((a,id)=>a+ITEMS[id].kg,0));
function sides(s){const b=inBag(s),o=[0,0];for(const id in b)for(const[,c]of b[id])o[c<COLS/2?0:1]+=ITEMS[id].kg/b[id].length;return o.map(kgOf)}
const onEdge=(cs,side,R)=>cs.some(([r,c])=>side==='top'?r===0:side==='bottom'?r===R-1:side==='side'?c===0||c===COLS-1:r===0||r===R-1||c===0||c===COLS-1);
const inCorner=(cs,R)=>cs.some(([r,c])=>(r===0||r===R-1)&&(c===0||c===COLS-1));
// What each kind of rule complains about: a list of ids (empty = happy).
const CHECK={
  all:x=>x.have.filter(id=>!ITEMS[id].opt&&!x.b[id]&&x.s.at[id].w!=='me'),
  pouch:x=>{const late=TRIP.rules.filter(R=>R[0]==='inpouch').flatMap(R=>R[1]);return x.have.filter(id=>ITEMS[id].liquid&&x.s.at[id].w==='bag'&&!late.includes(id))},
  inpouch:(x,ids)=>ids.filter(id=>x.b[id]&&x.s.at[id].w!=='pouch'),
  edge:(x,w,side,ground)=>x.have.filter(id=>has(w,id)&&((ground&&x.s.at[id].w==='me')||(x.b[id]&&!onEdge(x.b[id],side,x.R)))),
  rows:x=>x.have.filter(id=>x.b[id]&&x.b[id].some(([r])=>r>=x.R)),
  kg:(x,n)=>weigh(x.s)>n?['weight']:[],
  block:(x,who,w)=>x.s.cat?touching(CATCELLS.map(([r,c])=>[r+x.s.cat.r,c+x.s.cat.c]),x.m).filter(id=>has(w,id)):[],
  soft:(x,id)=>x.b[id]?touching(x.b[id],x.m).filter(o=>o!=='cat'&&!ITEMS[o].soft):[],
  full:x=>{const o=[];for(let r=0;r<x.R;r++)for(let c=0;c<COLS;c++){const k=x.m[r+','+c];if(!k||k==='pouch')o.push(r+','+c)}return o},
  apart:(x,a,b)=>{const o=new Set();for(const i of a)if(x.b[i])for(const k of touching(x.b[i],x.m))if(b.includes(k)){o.add(i);o.add(k)}return[...o]},
  near:(x,a,b)=>x.b[a]&&x.b[b]&&!touching(x.b[a],x.m).includes(b)?[a,b]:[],
  alone:(x,id)=>{const t=x.b[id]?touching(x.b[id],x.m):[];return t.length?[id,...t.filter(o=>o!=='cat')]:[]},
  up:(x,ids)=>ids.filter(id=>x.b[id]&&x.s.at[id].rot%4),
  middle:(x,ids)=>ids.filter(id=>x.b[id]&&onEdge(x.b[id],'any',x.R)),
  corner:(x,ids)=>ids.filter(id=>x.b[id]&&!inCorner(x.b[id],x.R)),
  bal:(x,n)=>{const[a,b]=sides(x.s);return Math.abs(kgOf(a-b))>n?['weight']:[]},
  max:(x,n)=>{const w=x.have.filter(id=>x.s.at[id].w==='me');return w.length>n?w:[]},
  on:(x,ids)=>ids.filter(id=>x.s.at[id].w!=='me'),
  gap:(x,h,w)=>{for(let r=0;r+h<=x.R;r++)for(let c=0;c+w<=COLS;c++){let ok=1;for(let i=0;i<h;i++)for(let k=0;k<w;k++)if(x.m[(r+i)+','+(c+k)])ok=0;if(ok)return[]}return['gap']},
};
// One entry per active rule: ids that break it.
function judge(s){
  const b=inBag(s),x={s,b,m:topMap(s,b),R:rowsAt(s.level),have:Object.keys(s.at)},out=[];
  for(let i=0;i<s.level;i++){const[k,...a]=TRIP.rules[i];out[i+1]=CHECK[k](x,...a)}
  return out;
}
const passes=s=>judge(s).every(x=>!x||!x.length);

// All ways to lay a set of liquids in the pouch, for each pouch turn.
function pouchFits(ids,rot){
  const{h,w}=turn('pouch',rot),out=[],used={},cur={};
  (function go(i){
    if(i===ids.length){out.push(JSON.parse(JSON.stringify(cur)));return}
    const id=ids[i],seen=new Set();
    for(let k=0;k<4;k++){const t=turn(id,k),sig=t.cells.join('|');if(seen.has(sig))continue;seen.add(sig);
      for(let r=0;r+t.h<=h;r++)for(let c=0;c+t.w<=w;c++){
        const cs=t.cells.map(([a,b])=>(a+r)+','+(b+c));if(cs.some(x=>used[x]))continue;
        cs.forEach(x=>used[x]=1);cur[id]={w:'pouch',r,c,rot:k};go(i+1);cs.forEach(x=>delete used[x]);delete cur[id];}}
  })(0);
  return out;
}
// Finds a full valid packing, keeping everything in `keep` where it is. Returns placements or null.
function solve(level,cat,keep={},budget=60000){
  const R=rowsAt(level),ids=IDS.filter(id=>ITEMS[id].from<=level&&!ITEMS[id].opt),opts=IDS.filter(id=>ITEMS[id].opt&&ITEMS[id].from<=level);
  const act=TRIP.rules.slice(0,level),of=k=>act.filter(r=>r[0]===k),full=of('full').length,kg=rule('kg',level)?.[1]??1e9,must=of('on').flatMap(r=>r[1]),max=rule('max',level)?.[1]??99;
  const late=TRIP.rules.filter(r=>r[0]==='inpouch').flatMap(r=>r[1]),dry=late.filter(id=>!of('inpouch').some(r=>r[1].includes(id))),bagged=of('pouch').length;
  const hate=(a,b)=>of('apart').some(r=>(r[1].includes(a)&&r[2].includes(b))||(r[1].includes(b)&&r[2].includes(a)))||of('alone').some(r=>r[1]===a||r[1]===b)||
    of('soft').some(r=>(r[1]===a&&b!=='cat'&&b!=='pouch'&&!ITEMS[b].soft)||(r[1]===b&&a!=='cat'&&!ITEMS[a].soft))||(b==='cat'&&of('block').some(r=>has(r[2],a)));
  const lone=of('alone').length+of('soft').length+of('apart').length+of('block').length;
  const wearable=ids.filter(id=>usable(id,level)&&!grounded(id,level));
  const subsets=[];
  for(let m=0;m<1<<wearable.length;m++){const w=wearable.filter((_,i)=>m>>i&1);if(w.length>max||must.some(id=>!w.includes(id)))continue;
    if(ids.some(id=>keep[id]&&(keep[id].w==='me')!==w.includes(id)))continue;subsets.push(w);}
  subsets.sort((a,b)=>a.length-b.length);
  let nodes=0;
  for(const worn of subsets){
    const bag=ids.filter(id=>!worn.includes(id));
    if(kgOf(bag.reduce((a,id)=>a+ITEMS[id].kg,0))>kg)continue;
    const inP=bag.filter(id=>ITEMS[id].liquid&&bagged&&(!dry.includes(id)||(keep[id]&&keep[id].w==='pouch'))),wet=inP.reduce((a,id)=>a+area(id),0);
    if(wet>6||(full&&bagged&&wet!==6))continue;
    const main=bag.filter(id=>!inP.includes(id)),free=COLS*R-(cat?4:0),need=main.reduce((a,id)=>a+area(id),0);
    if(need>free||(full&&free-need>opts.length))continue;
    const fits=[0,1,2,3].map(k=>bagged?pouchFits(inP,k).filter(f=>inP.every(id=>!keep[id]||keep[id].w!=='pouch'||!keep.pouch||keep.pouch.w!=='bag'||(keep[id].r===f[id].r&&keep[id].c===f[id].c&&cellsOf(id,keep[id]).sort().join()===cellsOf(id,f[id]).sort().join()))):[{}]);
    if(!fits.some(f=>f.length))continue;
    const g=Array.from({length:R},()=>Array(COLS).fill(0)),at={};let bad=false;
    if(cat)for(const[r,c]of CATCELLS)g[r+cat.r][c+cat.c]='cat';
    const ok=(id,cs,rot)=>{
      if(cs.some(([r,c])=>r<0||c<0||r>=R||c>=COLS||g[r][c]))return false;
      for(const r of act){const k=r[0];
        if(k==='edge'&&has(r[1],id)&&!onEdge(cs,r[2],R))return false;
        if(k==='up'&&r[1].includes(id)&&rot%4)return false;
        if(k==='middle'&&r[1].includes(id)&&onEdge(cs,'any',R))return false;
        if(k==='corner'&&r[1].includes(id)&&!inCorner(cs,R))return false}
      if(lone)for(const[r,c]of cs)for(const[a,b]of[[r-1,c],[r+1,c],[r,c-1],[r,c+1]]){const o=g[a]?.[b];if(o&&o!==1&&hate(id,o))return false}
      return true};
    const left=new Set(main);
    for(const id of main)if(keep[id]&&keep[id].w==='bag'){const p=keep[id],cs=cellsOf(id,p);
      if(!ok(id,cs,p.rot)){bad=true;break}cs.forEach(([r,c])=>g[r][c]=id);at[id]={w:'bag',r:p.r,c:p.c,rot:((p.rot%4)+4)%4};left.delete(id)}
    if(bad)continue;
    let air=free-need,found=null;
    const leaf=()=>{
      const pr=at.pouch?at.pouch.rot:0;
      for(const f of at.pouch?fits[pr]:[{}]){
        const s={level,cat,at:{...at,...f}};for(const w of worn)s.at[w]={w:'me',rot:0};
        if(full){let n=0;for(let r=0;r<R;r++)for(let c=0;c<COLS;c++)if(!g[r][c]||g[r][c]===1){if(!opts[n])return false;s.at[opts[n++]]={w:'bag',r,c,rot:0}}}
        if(passes(s)){found=s.at;return true}}
      return false};
    const go=k=>{
      if(++nodes>budget)return false;
      while(k<R*COLS&&g[k/COLS|0][k%COLS])k++;
      if(!left.size)return leaf();
      if(k>=R*COLS)return false;
      const r=k/COLS|0,c=k%COLS;
      for(const id of solve.mix?solve.mix([...left]):[...left]){const seen=new Set();left.delete(id);
        for(let q=0;q<4;q++){const t=turn(id,q),sig=t.cells.join('|');if(seen.has(sig))continue;seen.add(sig);
          const[fr,fc]=t.cells[0],cs=t.cells.map(([a,b])=>[a+r-fr,b+c-fc]);if(!ok(id,cs,q))continue;
          if(id==='pouch'&&!fits[q].length)continue;
          cs.forEach(([a,b])=>g[a][b]=id);at[id]={w:'bag',r:r-fr,c:c-fc,rot:q};
          if(go(k+1))return true;
          cs.forEach(([a,b])=>g[a][b]=0);delete at[id];}
        left.add(id)}
      if(air>0){air--;g[r][c]=1;if(go(k+1))return true;g[r][c]=0;air++}
      return false};
    if(go(0))return found;
    if(nodes>budget)return null;
  }
  return null;
}

/* The daily bag. A full bag is packed first and the rules are read off it afterwards, so it can always be packed. */
const UPS=['borek','plant','candle','flag','thermos','pickles','robot','jet','frame','mirror','fan','tophat','fedora','teddy','dino'];
function roller(seed){let a=Math.imul(seed+77,2654435761)>>>0;return()=>{a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}}
function makeDaily(n){
  const r=roller(n),pick=a=>a[Math.floor(r()*a.length)],mix=a=>{a=a.slice();for(let i=a.length-1;i>0;i--){const k=Math.floor(r()*(i+1));[a[i],a[k]]=[a[k],a[i]]}return a};
  const pool=ALL.filter(id=>!ITEMS[id].opt&&!ITEMS[id].liquid&&id!=='pouch'&&area(id)>1),who=pick(Object.keys(TRIPS)),R=n%3===2?5:4;
  for(;;){
    const cat=r()<.45?{r:Math.floor(r()*(R-1)),c:Math.floor(r()*7)}:null,g=Array.from({length:R},()=>Array(COLS).fill(0)),at={};if(cat)for(const[a,b]of CATCELLS)g[a+cat.r][b+cat.c]='cat';
    let air=0,todo=mix(pool);
    for(let k=0;k<R*COLS;k++){const y=k/COLS|0,x=k%COLS;if(g[y][x])continue;let done=0;
      for(const id of todo){for(const q of mix([0,1,2,3])){const t=turn(id,q),[a,b]=t.cells[0],cs=t.cells.map(([i,j])=>[i+y-a,j+x-b]);
          if(cs.some(([i,j])=>i<0||j<0||i>=R||j>=COLS||g[i][j]))continue;cs.forEach(([i,j])=>g[i][j]=id);at[id]={w:'bag',r:y-a,c:x-b,rot:q};done=id;break}
        if(done)break}
      if(done)todo=todo.filter(i=>i!==done);else air++}
    const ids=Object.keys(at);if(air<2||air>4||ids.length<6||ids.length>R*2)continue;
    const b=Object.fromEntries(ids.map(i=>[i,cellsOf(i,at[i])])),m=topMap({at,cat}),near=i=>touching(b[i],m),C=[],big=i=>area(i)>=3;
    for(const i of ids){const t=near(i),e=onEdge;
      for(const s of['top','bottom','side'])if(e(b[i],s,R)&&area(i)>2)C.push(['edge',[i],s]);
      if(inCorner(b[i],R))C.push(['corner',[i]]);if(!e(b[i],'any',R))C.push(['middle',[i]]);
      if(UPS.includes(i)&&!at[i].rot)C.push(['up',[i]],['up',[i]]);
      if(t.length>1&&t.every(o=>o!=='cat'&&ITEMS[o].soft))C.push(['soft',i],['soft',i]);
      for(const o of ids)if(o>i){if(t.includes(o)){if(r()<.3)C.push(['near',i,o])}else if(big(i)&&big(o)&&r()<.5)C.push(['apart',[i],[o]])}}
    const rules=[['all']],seen={},names=new Set();
    if(cat){const no=ids.filter(i=>!touching(CATCELLS.map(([y,x])=>[y+cat.r,x+cat.c]),m).includes(i)&&big(i));if(!no.length)continue;rules.push(['block','cat',[pick(no)]])}
    for(const c of mix(C)){if(rules.length>=5)break;const k=c[0],own=c.slice(1).flat().filter(i=>ITEMS[i]);if((seen[k]||0)>(k==='apart'?1:0)||own.some(i=>names.has(i)))continue;seen[k]=(seen[k]||0)+1;own.forEach(i=>names.add(i));rules.push(c)}
    if(rules.length<5)continue;
    return{daily:n,who,rows:R,wear:99,day:[1+n%6,1+n%6],bag:TRIPS[who].bag,items:Object.fromEntries(mix(ids).map(i=>[i,1])),rules,cat,sol:at};
  }
}
const decode=(ids,txt)=>{const o={};txt.split(' ').forEach((v,i)=>o[ids[i]]=v==='me'?{w:'me',rot:0}:{w:v[0]==='p'?'pouch':'bag',r:+v[1],c:+v[2],rot:+v[3]});return o};
