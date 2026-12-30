/* One Bag: pure game logic (no DOM). Tested separately in Node. */
const COLS=8, LIMIT=7, LAST=10, CATSPOTS=[]; // CATSPOTS filled from the solver check
const rowsAt=l=>l>=4?5:6;
// shape: rows of the item in its unturned position. from: the rule it arrives with.
const ITEMS={
  tees:    {shape:['##','##'],from:1,kg:.6,soft:1,wear:1},
  jeans:   {shape:['##','##','##'],from:1,kg:.9,soft:1,wear:1},
  shoes:   {shape:['##','##'],from:1,kg:1,wear:1},
  book:    {shape:['#','#'],from:1,kg:.8},
  umbrella:{shape:['####'],from:1,kg:.5},
  dryer:   {shape:['###','..#'],from:1,kg:.6,elec:1},
  shampoo: {shape:['#','#'],from:1,kg:.4,liquid:1},
  pouch:   {shape:['###','###'],from:2,kg:0,soft:1},
  tooth:   {shape:['##'],from:2,kg:.1,liquid:1,soft:1},
  sun:     {shape:['#'],from:2,kg:.2,liquid:1,soft:1},
  laptop:  {shape:['###','###'],from:3,kg:1.8,elec:1},
  jacket:  {shape:['###','###'],from:5,kg:1.1,soft:1,wear:1},
  globe:   {shape:['##','##'],from:8,kg:.8,liquid:1},
};
for(let i=1;i<=6;i++)ITEMS['sock'+i]={shape:['#'],from:10,kg:.1,soft:1,opt:1};
const IDS=Object.keys(ITEMS), CATCELLS=[[0,0],[0,1],[1,0],[1,1]];
const usable=(id,l)=>l>=5&&(ITEMS[id].wear||(ITEMS[id].liquid&&id!=='globe'));
const TURNS={};
for(const id of IDS){
  let c=[];ITEMS[id].shape.forEach((s,r)=>[...s].forEach((x,k)=>x==='#'&&c.push([r,k])));
  let h=ITEMS[id].shape.length,w=ITEMS[id].shape[0].length;TURNS[id]=[];
  for(let k=0;k<4;k++){
    TURNS[id].push({cells:c.slice().sort((a,b)=>a[0]-b[0]||a[1]-b[1]),h,w});
    c=c.map(([r,x])=>[x,h-1-r]);[h,w]=[w,h];
  }
}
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
// One entry per active rule: ids that break it (empty = satisfied).
function judge(s){
  const L=s.level,R=rowsAt(L),b=inBag(s),m=topMap(s,b),out=[],have=Object.keys(s.at);
  out[1]=have.filter(id=>!ITEMS[id].opt&&!b[id]&&s.at[id].w!=='me');
  if(L>=2)out[2]=have.filter(id=>ITEMS[id].liquid&&s.at[id].w==='bag'&&(id!=='globe'||L>=9));
  if(L>=3)out[3]=have.filter(id=>ITEMS[id].elec&&b[id]&&!b[id].some(([r])=>r===0));
  if(L>=4)out[4]=have.filter(id=>b[id]&&b[id].some(([r])=>r>=R));
  if(L>=5)out[5]=weigh(s)>LIMIT?['weight']:[];
  if(L>=6)out[6]=(s.at.shoes.w==='me'||(b.shoes&&!b.shoes.some(([r])=>r===R-1)))?['shoes']:[];
  if(L>=7)out[7]=touching(CATCELLS.map(([r,c])=>[r+s.cat.r,c+s.cat.c]),m).filter(id=>ITEMS[id].elec);
  if(L>=8)out[8]=b.globe?touching(b.globe,m).filter(id=>id!=='cat'&&!ITEMS[id].soft):[];
  if(L>=9)out[9]=b.globe&&s.at.globe.w!=='pouch'?['globe']:[];
  if(L>=10){out[10]=[];for(let r=0;r<R;r++)for(let c=0;c<COLS;c++){const x=m[r+','+c];if(!x||x==='pouch')out[10].push(r+','+c);}}
  return out;
}
// The globe counts for rule 2 only through rule 9, so one mistake never shows up twice.
{const j=judge;judge=function(s){const o=j(s);if(o[2])o[2]=o[2].filter(id=>id!=='globe');return o};}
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
  const R=rowsAt(level),ids=IDS.filter(id=>ITEMS[id].from<=level&&!ITEMS[id].opt);
  const wearable=ids.filter(id=>usable(id,level)&&!(id==='shoes'&&level>=6));
  const subsets=[];
  for(let m=0;m<1<<wearable.length;m++){const w=wearable.filter((_,i)=>m>>i&1);
    if(ids.some(id=>keep[id]&&(keep[id].w==='me')!==w.includes(id)))continue;subsets.push(w);}
  subsets.sort((a,b)=>a.length-b.length);
  let nodes=0;
  for(const worn of subsets){
    const bag=ids.filter(id=>!worn.includes(id));
    if(level>=5&&kgOf(bag.reduce((a,id)=>a+ITEMS[id].kg,0))>LIMIT)continue;
    const inP=bag.filter(id=>ITEMS[id].liquid&&level>=2&&(id!=='globe'||level>=9||(keep.globe&&keep.globe.w==='pouch')));
    if(inP.reduce((a,id)=>a+area(id),0)>6||(level>=10&&inP.reduce((a,id)=>a+area(id),0)!==6))continue;
    const main=bag.filter(id=>!inP.includes(id)),free=COLS*R-(cat?4:0),need=main.reduce((a,id)=>a+area(id),0);
    if(need>free||(level>=10&&free-need>6))continue;
    const fits=[0,1,2,3].map(k=>level>=2?pouchFits(inP,k).filter(f=>inP.every(id=>!keep[id]||keep[id].w!=='pouch'||!keep.pouch||keep.pouch.w!=='bag'||(keep[id].r===f[id].r&&keep[id].c===f[id].c&&cellsOf(id,keep[id]).sort().join()===cellsOf(id,f[id]).sort().join()))):[{}]);
    if(!fits.some(f=>f.length))continue;
    const g=Array.from({length:R},()=>Array(COLS).fill(0)),at={};let bad=false;
    if(cat)for(const[r,c]of CATCELLS)g[r+cat.r][c+cat.c]='cat';
    const ok=(id,cs)=>{
      if(cs.some(([r,c])=>r<0||c<0||r>=R||c>=COLS||g[r][c]))return false;
      if(ITEMS[id].elec&&level>=3&&!cs.some(([r])=>r===0))return false;
      if(ITEMS[id].elec&&level>=7&&cs.some(([r,c])=>CATCELLS.some(([a,b])=>Math.abs(a+cat.r-r)+Math.abs(b+cat.c-c)===1)))return false;
      if(id==='shoes'&&level>=6&&!cs.some(([r])=>r===R-1))return false;
      return true};
    const left=new Set(main);
    for(const id of main)if(keep[id]&&keep[id].w==='bag'){const p=keep[id],cs=cellsOf(id,p);
      if(!ok(id,cs)){bad=true;break}cs.forEach(([r,c])=>g[r][c]=id);at[id]={w:'bag',r:p.r,c:p.c,rot:((p.rot%4)+4)%4};left.delete(id)}
    if(bad)continue;
    let air=free-need,found=null;
    const leaf=()=>{
      const pr=at.pouch?at.pouch.rot:0;
      for(const f of at.pouch?fits[pr]:[{}]){
        const s={level,cat,at:{...at,...f}};for(const w of worn)s.at[w]={w:'me',rot:0};
        if(level>=10){let n=1;for(let r=0;r<R;r++)for(let c=0;c<COLS;c++)if(!g[r][c]||g[r][c]===1)s.at['sock'+n++]={w:'bag',r,c,rot:0}}
        if(passes(s)){found=s.at;return true}}
      return false};
    const go=k=>{
      if(++nodes>budget)return false;
      while(k<R*COLS&&g[k/COLS|0][k%COLS])k++;
      if(!left.size)return leaf();
      if(k>=R*COLS)return false;
      const r=k/COLS|0,c=k%COLS;
      for(const id of[...left]){const seen=new Set();left.delete(id);
        for(let q=0;q<4;q++){const t=turn(id,q),sig=t.cells.join('|');if(seen.has(sig))continue;seen.add(sig);
          const[fr,fc]=t.cells[0],cs=t.cells.map(([a,b])=>[a+r-fr,b+c-fc]);if(!ok(id,cs))continue;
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
