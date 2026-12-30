/* A pen that can't draw straight. Shapes are lists of points: "x,y x,y! x,y z".
   ! marks a sharp corner, a final z closes the shape. Every line drifts, swells and tapers, and has 3 takes. */
const INK='#2a1a2e';
function dice(seed){let a=seed*2654435761>>>0||1;return()=>{a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}}
function wander(seed,step){const r=dice(seed),v=Array.from({length:64},()=>r()*2-1);return x=>{x/=step;const i=Math.floor(x),f=x-i,s=f*f*(3-2*f);return v[i&63]*(1-s)+v[i+1&63]*s}}
function parse(d){const z=/z\s*$/.test(d);return{z,pts:d.replace(/z\s*$/,'').trim().split(/\s+/).map(p=>{const s=p.endsWith('!'),[x,y]=p.replace('!','').split(',').map(Number);return{x,y,s}})}}
function curve(P,closed){ // Catmull-Rom through the points
  const out=[],n=P.length,g=i=>closed?P[(i+n)%n]:P[Math.max(0,Math.min(n-1,i))];
  for(let i=0;i<(closed?n:n-1);i++){const a=g(i-1),b=g(i),c=g(i+1),d=g(i+2),k=Math.max(2,Math.ceil(Math.hypot(c.x-b.x,c.y-b.y)/7));
    for(let j=0;j<k;j++){const t=j/k,u=t*t,w=u*t;out.push([.5*(2*b.x+(c.x-a.x)*t+(2*a.x-5*b.x+4*c.x-d.x)*u+(3*b.x-a.x-3*c.x+d.x)*w),.5*(2*b.y+(c.y-a.y)*t+(2*a.y-5*b.y+4*c.y-d.y)*u+(3*b.y-a.y-3*c.y+d.y)*w)])}}
  if(!closed)out.push([P[n-1].x,P[n-1].y]);return out}
function pieces(d){ // split at sharp corners, the way a hand lifts the pen
  const{z,pts}=parse(d);if(!pts.some(p=>p.s))return[{p:curve(pts,z),z}];
  let q=pts;if(z){const i=pts.findIndex(p=>p.s);q=[...pts.slice(i),...pts.slice(0,i),pts[i]]}
  const out=[];let cur=[q[0]];for(let i=1;i<q.length;i++){cur.push(q[i]);if(q[i].s&&i<q.length-1){out.push(cur);cur=[q[i]]}}out.push(cur);return out.map(p=>({p:curve(p,false),z:false}))}
const n1=v=>v.toFixed(1);
const poly=a=>'M'+a.map(p=>n1(p[0])+' '+n1(p[1])).join('L')+'Z';
function inkPath(d,w,seed,take,drift=1.5){
  return pieces(d).map(({p,z},k)=>{
    const s=seed*31+k*7,nx=wander(s,46),ny=wander(s+1,46),jx=wander(s*3+take*17+5,30),jy=wander(s*3+take*17+6,30),nw=wander(s+2,38);
    if(z)p=[...p,p[0],p[1]];const L=[];let len=0;for(let i=0;i<p.length;i++){if(i)len+=Math.hypot(p[i][0]-p[i-1][0],p[i][1]-p[i-1][1]);L.push(len)}
    const q=p.map(([x,y],i)=>[x+nx(L[i])*drift+jx(L[i])*.8,y+ny(L[i])*drift+jy(L[i])*.8]);
    const l=[],r=[],edge=Math.min(16,len*.3);
    q.forEach(([x,y],i)=>{const a=q[Math.max(0,i-1)],b=q[Math.min(q.length-1,i+1)],dx=b[0]-a[0],dy=b[1]-a[1],h=Math.hypot(dx,dy)||1;
      const press=w/2*(1+nw(L[i])*.36)*(.5+.5*Math.min(1,L[i]/edge,(len-L[i])/edge+.15));l.push([x-dy/h*press,y+dx/h*press]);r.push([x+dy/h*press,y-dx/h*press])});
    return poly([...l,...r.reverse()])}).join('')}
function blotPath(d,seed,off,drift=2.2){const all=[];pieces(d).forEach(({p})=>all.push(...p));const nx=wander(seed*13+3,70),ny=wander(seed*13+4,70);let len=0;
  return poly(all.map((p,i)=>{if(i)len+=Math.hypot(p[0]-all[i-1][0],p[1]-all[i-1][1]);return[p[0]+nx(len)*drift+off[0],p[1]+ny(len)*drift+off[1]]}))}
/* The three marks: flat colour printed slightly off, a pen line, and a pencil scribble. */
const F=(c,d,off=[4,3])=>({k:'f',c,d,off}),L=(d,w=6.500,c=INK)=>({k:'l',c,d,w}),S=(c,x,y,w,h,n=7,sw=4,lean=.25)=>({k:'s',c,x,y,w,h,n,sw,lean});
const pencil=S; // the game itself uses S for its state
const both=(c,d,w,off)=>[F(c,d,off),L(d,w)];
const raw=h=>({k:'r',h});
function draw(ops,seed=1){let i=0;return ops.flat(9).map(o=>{const s=seed*97+ ++i;
  if(o.k==='r')return o.h;if(o.k==='f')return`<path fill="${o.c}" d="${blotPath(o.d,s,o.off)}"/>`+(o.c.startsWith('var')?'':`<path fill="url(#grain)" d="${blotPath(o.d,s,o.off)}"/>`);
  let d=o.d,w=o.w,c=o.c;if(o.k==='s'){const r=dice(s),p=[];for(let k=0;k<=o.n;k++){const y=o.y+o.h*k/o.n,e=o.w*.12;p.push(k%2?`${n1(o.x+o.w-r()*e)},${n1(y-o.lean*o.h*.4)}`:`${n1(o.x+r()*e)},${n1(y)}`)}d=p.map(x=>x+'!').join(' ');w=o.sw}
  return[0,1,2].map(t=>`<path class="t${t}" fill="${c}" d="${inkPath(d,w,s,t,o.k==='s'?1:1.5)}"/>`).join('')}).join('')}
const box=(x,y,w,h,r=8)=>`${x+r},${y} ${x+w/2},${y-1} ${x+w-r},${y} ${x+w},${y+r} ${x+w+1},${y+h/2} ${x+w},${y+h-r} ${x+w-r},${y+h} ${x+w/2},${y+h+1} ${x+r},${y+h} ${x},${y+h-r} ${x-1},${y+h/2} ${x},${y+r} z`;
const oval=(x,y,a,b=a)=>Array.from({length:10},(_,i)=>n1(x+a*Math.cos(i*.6283-1.9))+','+n1(y+b*Math.sin(i*.6283-1.9))).join(' ')+' z';
/* Hand-cut frames for buttons and paper, drawn to the element's real size. */
function frame(e,i){const w=e.offsetWidth,h=e.offsetHeight,k=w+'x'+h;if(!w||e._fr===k)return;e._fr=k;let s=e.querySelector(':scope>.fr');if(!s){e.insertAdjacentHTML('afterbegin','<svg class="fr" aria-hidden="true"></svg>');s=e.firstChild}
  const kind=e.dataset.fr,seed=i*5+w%7+3,r=kind==='paper'?2:kind==='dot'?Math.min(w,h)*.42:Math.min(13,h*.3),d=kind==='paper'?`0,1! ${w*.4},0 ${w},2! ${w-1},${h*.6} ${w},${h}! ${w*.55},${h-2} ${w*.3},${h} 1,${h-1}! 0,${h*.4} z`:kind==='dot'?oval(w/2,h/2,Math.min(w/2,h*.62)-1,h/2-1):box(1,1,w-2,h-2,r);
  s.setAttribute('viewBox',`0 0 ${w} ${h}`);
  s.innerHTML=(kind==='paper'?`<path class="sh" d="${blotPath(d,seed,[4,6],1)}"/><path class="ff" d="${blotPath(d,seed,[0,0],1.6)}"/><path fill="url(#copy)" d="${blotPath(d,seed,[0,0],1.6)}"/>`:`<path class="ff" d="${blotPath(d,seed,kind==='dot'?[1,1]:[2,2],1.2)}"/><path class="fi" d="${inkPath(d,kind==='dot'?2.2:3.2,seed,0,1)}"/>`)}
