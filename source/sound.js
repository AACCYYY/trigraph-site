/* Every sound is computed from scratch, no recordings. Buffers are plain Float32Arrays, so they can be tested. */
const SR=44100,TAU=Math.PI*2;
const buf=s=>new Float32Array(Math.ceil(s*SR));
const hiss=seed=>{const r=dice(seed);return()=>r()*2-1};
function biquad(x,type,f,q=.7){ // f may be a number or a function of time
  const y=new Float32Array(x.length);let x1=0,x2=0,y1=0,y2=0,b0,b1,b2,a1,a2;
  for(let i=0;i<x.length;i++){if(i%32===0){const w=TAU*Math.min(.45*SR,typeof f==='function'?f(i/SR):f)/SR,c=Math.cos(w),a=Math.sin(w)/(2*q),n=1+a;
      if(type==='low'){b1=(1-c)/n;b0=b2=b1/2}else if(type==='high'){b1=-(1+c)/n;b0=b2=-b1/2}else{b0=a/n;b1=0;b2=-a/n}a1=-2*c/n;a2=(1-a)/n}
    const v=b0*x[i]+b1*x1+b2*x2-a1*y1-a2*y2;x2=x1;x1=x[i];y2=y1;y1=v;y[i]=v}return y}
const add=(a,b,at=0,g=1)=>{const o=Math.round(at*SR);for(let i=0;i<b.length&&i+o<a.length;i++)a[i+o]+=b[i]*g;return a};
const level=(a,p)=>{let m=0;for(const v of a)m=Math.max(m,Math.abs(v));const n=Math.min(220,a.length);for(let i=0;i<a.length;i++)a[i]*=p/(m||1);for(let i=0;i<n;i++)a[a.length-1-i]*=i/n;return a};
/* Struck objects: a sum of decaying modes. The frequency ratios are what make wood, metal or glass. */
const BAR=[1,2.756,5.404,8.933],GLASS=[1,2.32,4.25,6.63,9.38],PLATE=[1,1.59,2.14,2.65,3.16];
function strike(f,ratios,decay,secs,seed=1,tilt=1){const a=buf(secs),r=dice(seed);ratios.forEach((k,m)=>{const ph=r()*TAU,g=1/(1+m*tilt),d=decay/(1+m*.8),fr=f*k*(1+(r()-.5)*.01);if(fr<SR/2.2)for(let i=0;i<a.length;i++){const t=i/SR;a[i]+=g*Math.exp(-t/d)*Math.sin(TAU*fr*t+ph)}});for(let i=0;i<60;i++)a[i]*=i/60;return a}
function puff(secs,decay,seed,type,f,q){const a=buf(secs),n=hiss(seed);for(let i=0;i<a.length;i++)a[i]=n()*Math.exp(-i/SR/decay)*Math.min(1,i/90);return biquad(a,type,f,q)}
function thud(f0,f1,decay,secs){const a=buf(secs);let p=0;for(let i=0;i<a.length;i++){const t=i/SR;p+=TAU*(f1+(f0-f1)*Math.exp(-t/.025))/SR;a[i]=Math.sin(p)*Math.exp(-t/decay)*Math.min(1,i/40)}return a}
function crackle(secs,rate,seed,lo,shape=t=>1){const a=buf(secs),r=dice(seed);let t=0;while(t<secs-.02){t+=-Math.log(1-r()*.999)/rate;const g=(.2+r()**3)*shape(t/secs),n=20+r()*90|0,o=t*SR|0;for(let i=0;i<n&&o+i<a.length;i++)a[o+i]+=(r()*2-1)*g*(1-i/n)}return biquad(a,'high',lo)}
/* A zip is a row of teeth clicking past the slider: speed = clicks per second, two metal resonances. */
function zipper(secs,speed,seed){const a=buf(secs),r=dice(seed);let t=0;while(t<secs-.01){t+=1/(speed(t/secs)*(1+(r()-.5)*.14));const o=t*SR|0,g=.6+r()*.4;for(let i=0;i<34&&o+i<a.length;i++)a[o+i]+=(r()*2-1)*g*Math.exp(-i/9)}
  const u=add(biquad(a,'band',3100,2.2),biquad(a,'band',5900,3),0,.7);return add(u,biquad(a,'band',900,1.2),0,.5)}
/* A cat: buzzing vocal folds through mouth resonances that open and close. */
function meow(secs,lo,hi,seed){const a=buf(secs),n=hiss(seed);let p=0;for(let i=0;i<a.length;i++){const t=i/a.length,f=lo+(hi-lo)*Math.sin(Math.PI*Math.min(1,t*1.12)**.72)+Math.sin(TAU*6.2*i/SR)*9*t;p=(p+f/SR)%1;const g=p<.62?Math.sin(Math.PI*p/.62)**2:0;a[i]=((g-.31)+n()*.05)*Math.min(1,t*9)*Math.min(1,(1-t)*3.4)}
  const o=t=>Math.sin(Math.PI*Math.min(1,t/secs*1.1)),m=buf(secs);[[t=>480+720*o(t),5,1],[t=>2300-650*o(t),7,.75],[()=>3500,8,.4]].forEach(([f,q,g])=>add(m,biquad(a,'band',f,q),0,g));return m}
function purr(secs,seed){const a=buf(secs),n=hiss(seed);let p=0;for(let i=0;i<a.length;i++){const t=i/SR,b=(t%1.5)/1.5,f=b<.55?26:22;p+=f/SR;a[i]=n()*Math.pow(Math.max(0,Math.sin(TAU*p)),3)*(b<.55?1:.7)*Math.min(1,t*4,(secs-t)*4)}return add(biquad(a,'low',240,1.4),biquad(a,'band',620,1),0,.25)}
/* Bubbles ring at a pitch set by their size and rise as they pop. */
function bubbles(secs,n,seed){const a=buf(secs),r=dice(seed);for(let k=0;k<n;k++){const o=r()*(secs-.08)*SR|0,f=500+r()*1500,d=.012+r()*.02;let p=0;for(let i=0;i<d*5*SR&&o+i<a.length;i++){const t=i/SR;p+=TAU*f*(1+t*9)/SR;a[o+i]+=Math.sin(p)*Math.exp(-t/d)*(.3+r()*.02)}}return a}
/* Plucked string (Karplus-Strong): a noise burst running round a delay line that loses its highs each lap. */
function pluck(midi,secs,seed,bright=.5,loss=.996){const f=440*2**((midi-69)/12),P=SR/f-.5,N=Math.ceil(P)-1,fr=Math.ceil(P)-P,a=buf(secs),r=dice(seed),d=new Float32Array(N+1);let lp=0;for(let i=0;i<=N;i++){lp+=bright*(r()*2-1-lp);d[i]=lp}
  let i0=0,last=0;for(let i=0;i<a.length;i++){const x=d[i0],y=d[(i0+1)%(N+1)],v=x*(1-fr)+y*fr;a[i]=x;d[i0]=loss*(.5*v+.5*last);last=v;i0=(i0+1)%(N+1)}return a}
function vibes(midi,secs){const f=440*2**((midi-69)/12),a=buf(secs);for(let i=0;i<a.length;i++){const t=i/SR;a[i]=(Math.exp(-t/.9)*Math.sin(TAU*f*t)+.22*Math.exp(-t/.22)*Math.sin(TAU*f*4*t)+.06*Math.exp(-t/.05)*Math.sin(TAU*f*10*t))*(1+.22*Math.sin(TAU*5.2*t))*Math.min(1,i/50)}return a}
const bell=(f,secs)=>strike(f,[1,2,3.01,4.2],.7,secs,3,1.6);
const mix=(secs,...p)=>{const a=buf(secs);for(const[b,at=0,g=1]of p)add(a,b,at,g);return a};
const cloth=s=>mix(.3,[puff(.3,.05,s,'low',900),0,1.2],[puff(.28,.09,s+1,'band',2300,.6),.01,.35],[thud(120,62,.06,.25),.005,.5]);
const RECIPES={
  pick:s=>mix(.12,[puff(.12,.018,s,'band',1500,.8),0,1],[thud(300,420,.025,.1),0,.4]),
  soft:cloth,
  bed:s=>mix(.4,[puff(.4,.09,s,'low',480),0,1],[thud(95,48,.1,.35),0,.7]),
  shoes:s=>mix(.36,[thud(170,88,.045,.3),0,1],[puff(.1,.012,s,'low',1900),0,.7],[thud(185,95,.045,.25),.085,.85],[puff(.1,.012,s+4,'low',2100),.085,.6]),
  book:s=>mix(.3,[thud(210,120,.035,.3),0,1],[strike(330,BAR,.03,.2,s),0,.35],[puff(.2,.014,s,'low',2600),0,.8],[puff(.2,.05,s+2,'band',3200,.5),.02,.12]),
  umbrella:s=>mix(.4,[strike(690,BAR,.07,.4,s,.7),0,.6],[thud(240,150,.03,.2),0,.8],[strike(1240,BAR,.04,.2,s+3),.05,.22]),
  dryer:s=>mix(.35,[strike(410,PLATE,.035,.3,s,.6),0,.8],[thud(200,130,.03,.2),0,.8],[crackle(.12,90,s,1800),.02,.4]),
  shampoo:s=>mix(.3,[strike(520,PLATE,.03,.2,s),0,.6],[thud(260,190,.05,.25),0,.8],[bubbles(.25,3,s),.03,.5]),
  pouch:s=>mix(.45,[crackle(.42,260,s,2600,t=>(1-t)**1.5),0,1],[puff(.2,.03,s,'low',700),0,.3]),
  tooth:s=>mix(.25,[strike(760,PLATE,.022,.2,s),0,.6],[puff(.1,.015,s,'band',1800,.8),0,.7],[thud(280,210,.02,.1),0,.5]),
  laptop:s=>mix(.4,[strike(290,PLATE,.05,.35,s,.5),0,.7],[thud(150,80,.05,.3),0,1],[strike(1900,BAR,.02,.1,s),0,.15]),
  globe:s=>mix(1.1,[strike(1180,GLASS,.32,1.1,s,.6),0,.55],[thud(230,140,.04,.2),0,.9],[bubbles(.5,7,s),.08,.3]),
  turn:s=>mix(.16,[puff(.16,.035,s,'band',t=>900+7000*t,1.4),0,1]),
  no:s=>mix(.42,[strike(128,[1,2,3,4,5.02],.09,.3,s,.45),0,.8],[strike(120,[1,2,3,4,5.02],.12,.3,s+1,.45),.14,.9]),
  zip:s=>mix(1.5,[zipper(.56,t=>70+120*t,s),0,1],[strike(2100,BAR,.02,.1,s),.56,.4],[thud(190,120,.03,.1),.56,.5],[zipper(.16,()=>95,s+1),.78,.6],[zipper(.42,t=>120+190*t,s+2),.98,1.15],[strike(1700,BAR,.035,.15,s+3),1.38,.5]),
  zipq:s=>mix(.78,[zipper(.66,t=>80+210*t,s),0,1],[strike(1700,BAR,.035,.15,s+3),.64,.5]),
  shut:s=>mix(.5,[thud(130,52,.11,.5),0,1],[puff(.4,.05,s,'low',800),0,.8],[strike(240,PLATE,.05,.3,s),0,.3]),
  stamp:s=>mix(.35,[thud(180,70,.05,.35),0,1],[puff(.1,.01,s,'low',3000),0,.9],[strike(620,BAR,.02,.1,s),.004,.25],[strike(480,BAR,.03,.2,s+2),.13,.12]),
  ding:()=>mix(2,[bell(659.26,1.9),0,.8],[bell(523.25,1.5),.42,.9]),
  meow:s=>meow(.75,430,790,s),mrrp:s=>meow(.3,380,620,s),purr:s=>purr(3,s),
  wear:s=>mix(.6,[cloth(s),0,.8],[puff(.5,.12,s+5,'band',t=>1400+2600*t,.8),.08,.5],[cloth(s+9),.28,.6]),
  foam:s=>mix(.9,[bubbles(.85,34,s),0,.8],[puff(.5,.16,s,'band',2600,.5),0,.3]),
  brush:s=>{const a=buf(.9),n=hiss(s);for(let i=0;i<a.length;i++){const t=i/SR;a[i]=n()*Math.abs(Math.sin(TAU*3.4*t))**1.5*Math.min(1,(.9-t)*8)}return biquad(a,'band',3400,1.1)},
  squirt:s=>mix(.4,[puff(.3,.08,s,'band',t=>700+1500*t,2.5),0,1],[bubbles(.35,5,s),.03,.5]),
  plane:s=>{const a=buf(3.2),n=hiss(s);for(let i=0;i<a.length;i++){const t=i/a.length;a[i]=n()*Math.sin(Math.PI*t)**1.6}return add(biquad(a,'low',t=>1500-330*t,.8),biquad(a,'band',t=>780-170*t,6),0,.8)},
};
/* Agents talk in vowels: the same buzzing source as the cat, through human mouth shapes. */
const VOWELS=[[700,1150],[400,2100],[320,2500],[480,900],[340,800],[560,1500]];
function babble(f0,n,seed){const r=dice(seed),dur=.13,a=buf(n*dur+.12);for(let k=0;k<n;k++){const v=VOWELS[r()*6|0],w=VOWELS[r()*6|0],s=buf(dur*1.05),f=f0*(.9+r()*.28)*(k===n-1?1.12:1);let p=0;for(let i=0;i<s.length;i++){const t=i/s.length;p=(p+f*(1-.12*t)/SR)%1;s[i]=((p<.55?Math.sin(Math.PI*p/.55)**2:0)-.27)*Math.min(1,t*12,(1-t)*6)}
    add(a,biquad(s,'band',t=>v[0]+(w[0]-v[0])*t/dur,6),k*dur+r()*.02);add(a,biquad(s,'band',t=>v[1]+(w[1]-v[1])*t/dur,9),k*dur+r()*.02,.55)}return a}
RECIPES.belt=s=>{const a=buf(1.9),n=hiss(s);for(let i=0;i<a.length;i++){const t=i/SR;a[i]=(n()*.6+Math.sin(TAU*58*t)*.8+Math.sin(TAU*116.500*t)*.4)*Math.min(1,t*6,(1.9-t)*5)}const m=biquad(a,'low',420,.8),c=puff(.05,.008,s,'band',1500,1);for(let t=.1;t<1.7;t+=.155)add(m,c,t,.55);return m};
RECIPES.scan=s=>mix(.75,[strike(1318.500,[1,2],.12,.3,s),0,.8],[strike(1318.500,[1,2],.12,.3,s),.16,.8],[puff(.6,.3,s,'band',t=>300+900*t,3),.1,.5]);
AGENTVOICE.forEach(([f,n],i)=>RECIPES['agent'+i]=s=>babble(f,n,s*5+i));
const woof=(f,s)=>{const a=buf(.17),n=hiss(s);let p=0;for(let i=0;i<a.length;i++){const t=i/SR;p=(p+f*(1.5-3.2*t)/SR)%1;a[i]=((p<.5?1:-.6)*.6+n()*.5)*Math.min(1,t*90)*Math.exp(-t/.05)}return mix(.17,[biquad(a,'band',700,1.6),0,1],[biquad(a,'band',1500,2.5),0,.6])};
RECIPES.agent12=s=>mix(.62,[woof(210,s),0,1],[woof(225,s+1),.24,.95]); // the dog
RECIPES.agent18=s=>{const a=babble(120,6,s);for(let i=0;i<a.length;i++)a[i]*=Math.sign(Math.sin(TAU*62*i/SR))*.5+.5;return a}; // the machine
const PEAK={belt:.26,scan:.26,ding:.42,purr:.3,plane:.4,pick:.3,turn:.28,no:.42,meow:.4,mrrp:.35,zip:.5,zipq:.5,foam:.4,brush:.3,squirt:.4};
const render=(n,seed=1)=>level(RECIPES[n](seed*11),PEAK[n]||(n.startsWith('agent')?.4:.62));
const VOICE={tees:'soft',jeans:'soft',jacket:'soft',sun:'tooth'};
for(const[k,v]of Object.entries({globe:'pickles mirror frame helmet cubes',shoes:'boots mboots rocks rock coal',umbrella:'broom wand flag candle whisk saw thermos pan keys fork',laptop:'robot fan jet laser headset',shampoo:'oil sauce juice coffee pops ball',pouch:'hanky carton fakeid cards plane',book:'manual half1 half2 borek crayons cheese dino garlic plant carrots fish tophat pcap'}))for(const i of v.split(' '))VOICE[i]=k;
const voiceOf=id=>VOICE[id]||(RECIPES[id]?id:ITEMS[id]?.soft?'soft':'book');

/* Hold music, one song per passenger. All written for this game.
   Time runs in eighths. chords: one voicing per bar. bass: notes for each hit in bassOn. tune: one row per bar, 0 = keep holding.
   comp/bassOn/beat: which eighths are played. Every row of a song has the same length, which is its metre. */
const x_=s=>[...s].map(c=>c==='.'?0:c==='x'?1:.55);
const SONGS={
  // a bossa for somewhere warm
  you:{bpm:92,up:3.5,swing:.1,late:4,late2:6,comp:'guitar',bassI:'bass',lead:'vibes',harm:'guitar2',cOn:'x..o..o.',bOn:'x..ox...',
    chords:[[57,60,64,67],[54,60,63,69],[53,58,62,65],[52,58,62,67],[55,60,64,67],[54,60,63,66],[53,58,62,65],[57,60,62,65]],
    bass:[[41,48,48],[38,45,45],[43,38,38],[36,43,43],[45,40,40],[38,45,45],[43,36,36],[41,36,36]],
    tune:[[69,0,72,0,76,0,0,72],[75,0,74,72,0,69,66,0],[67,0,70,0,74,0,0,70],[72,0,0,70,0,67,64,0],[69,0,67,0,64,0,0,67],[66,0,69,0,72,0,75,0],[74,0,70,0,76,0,74,70],[69,0,0,0,0,72,0,0]],
    beat:[['shaker','xoxoxoxo',.15,2],['clave','x..x..x...x.x...',.13,7]]},
  // nine beats, the way they dance at her nephew's wedding
  nana:{bpm:122,up:2,swing:0,comp:'saz',bassI:'bass',lead:'clarinet',harm:'saz2',cOn:'x.o.x.oo.',bOn:'x...x.x..',
    chords:[[62,66,69],[62,66,69],[60,63,67],[62,66,69],[62,67,70],[62,67,70],[60,63,67],[62,66,69]],
    bass:[[38,45,38],[38,45,42],[36,43,39],[38,45,38],[43,38,43],[43,46,43],[36,39,43],[38,42,38]],
    tune:[[69,0,74,0,75,74,72,74,0],[78,0,75,0,74,0,72,70,69],[72,0,74,0,75,0,74,72,70],[69,0,70,0,69,67,66,0,0],[67,0,70,0,74,0,72,70,0],[70,0,72,0,74,0,75,74,72],[75,0,74,72,70,0,72,70,67],[69,0,67,0,66,0,62,0,0]],
    beat:[['dum','x...x....',.36,2],['tek','..x...x.o',.24,2],['shaker','oooooooox',.09,7]]},
  // a toy piano and a recorder that is trying its best
  kid:{bpm:128,up:3,swing:0,comp:'uke',bassI:'tuba',lead:'toy',harm:'recorder',cOn:'..x...x.',bOn:'x...x...',
    chords:[[60,64,67],[60,64,69],[60,65,69],[59,62,67],[60,64,67],[60,64,69],[59,65,67],[60,64,67]],
    bass:[[36,43],[45,40],[41,36],[43,38],[36,43],[45,40],[43,38],[36,43]],
    tune:[[72,0,76,0,79,0,76,0],[81,0,79,76,72,0,0,0],[77,0,81,0,84,0,81,0],[83,81,79,0,74,0,0,0],[72,76,79,76,84,0,79,0],[81,0,84,0,76,0,0,0],[77,76,74,0,79,0,77,74],[72,0,0,79,72,0,0,0]],
    beat:[['woodhi','x.x.x.x.',.2,2],['woodlo','..x...xx',.2,7]]},
  // steel drums and sleigh bells: he couldn't choose
  snow:{bpm:104,up:2.5,swing:.06,comp:'uke',bassI:'bass',lead:'steel',harm:'vibes',cOn:'x..x.xo.',bOn:'x..x..x.',
    chords:[[62,67,71],[60,64,67],[62,66,69],[62,67,71],[59,64,67],[60,64,67],[60,66,69],[62,67,71]],
    bass:[[43,38,43],[36,43,40],[38,45,42],[43,47,43],[40,47,43],[36,43,40],[38,45,42],[43,38,43]],
    tune:[[74,0,71,74,0,71,67,0],[76,0,72,76,0,72,67,0],[78,0,74,78,0,76,74,0],[79,0,0,74,0,71,0,0],[76,0,79,76,0,74,71,0],[72,0,76,72,0,71,67,0],[69,0,74,69,0,72,71,69],[67,0,0,71,67,0,0,0]],
    beat:[['sleigh','x.o.x.o.',.16,2],['shaker','.o.o.oxo',.12,6],['clave','x..x..x.',.09,8]]},
  // a waltz for accordion
  chef:{bpm:156,up:3,swing:0,comp:'guitar',bassI:'bass',lead:'accordion',harm:'accordion2',cOn:'..x.x.',bOn:'x.....',
    chords:[[60,64,69],[60,64,69],[62,65,69],[60,64,69],[59,64,68],[62,64,68],[60,64,69],[60,64,69],[62,65,69],[62,65,69],[60,64,69],[60,64,69],[59,64,68],[62,64,68],[60,64,69],[60,64,69]],
    bass:[[45],[40],[38],[45],[40],[47],[45],[40],[38],[41],[45],[40],[40],[47],[45],[45]],
    tune:[[76,0,81,0,84,0],[83,0,81,0,76,0],[77,0,81,0,86,0],[84,0,81,0,76,0],[80,0,83,0,86,0],[88,86,84,83,80,0],[81,0,84,0,83,81],[76,0,0,0,0,0],[86,0,84,0,81,0],[77,0,81,0,84,0],[84,0,83,0,81,0],[76,0,72,0,76,0],[80,0,76,0,80,0],[83,0,86,0,83,80],[81,0,0,0,76,0],[69,0,0,0,0,0]],
    beat:[['brush','x.o.o.',.16,2],['triangle','x.....',.12,7]]},
  // a tango for organ, played alone, at night
  vamp:{bpm:100,up:2,swing:0,comp:'harpsi',bassI:'bass',lead:'organ',harm:'theremin',cOn:'x.o.x.o.',bOn:'x..xx.x.',
    chords:[[57,62,65],[58,62,67],[57,61,64,67],[57,62,65],[58,62,65],[58,62,67],[57,61,64,67],[57,62,65]],
    bass:[[38,38,45,41],[43,43,38,46],[45,45,40,37],[38,38,45,41],[46,46,41,38],[43,43,38,46],[45,45,40,43],[38,38,45,38]],
    tune:[[74,0,0,73,74,0,77,0],[79,0,77,0,74,0,70,0],[73,0,0,76,79,0,76,0],[77,0,74,0,69,0,0,0],[77,0,0,74,70,0,74,0],[74,0,70,0,67,0,70,0],[69,0,73,0,76,0,79,0],[74,0,0,0,62,0,0,0]],
    beat:[['snare','x..xx.x.',.13,2],['woodlo','x...x...',.14,7]]},
  // slow, wide and slightly weightless
  astro:{bpm:80,up:2,swing:0,arp:1,comp:'synth',bassI:'synthbass',lead:'theremin',harm:'vibes',cOn:'xoxoxoxo',bOn:'x.....o.',
    chords:[[64,67,71,78],[64,67,72,79],[62,67,71,79],[62,66,69,78],[64,67,71,78],[64,67,72,79],[62,67,71,79],[62,66,69,78]],
    bass:[[40,40],[36,43],[43,38],[38,45],[40,40],[36,43],[43,38],[38,42]],
    tune:[[71,0,0,0,74,0,0,0],[76,0,0,0,0,0,74,0],[71,0,0,0,67,0,0,0],[69,0,0,0,0,0,0,0],[71,0,0,0,76,0,0,0],[79,0,0,0,78,0,76,0],[74,0,0,0,71,0,0,0],[66,0,0,0,69,0,0,0]],
    beat:[['blip','..x...x.',.1,2],['kick','x...x...',.4,5],['shaker','oooooooo',.08,8]]},
  // on tiptoe, behind a curtain
  magic:{bpm:104,up:2.5,swing:.3,comp:'pizz',bassI:'pizzbass',lead:'clarinet',harm:'vibes',cOn:'..x...x.',bOn:'x...x...',
    chords:[[62,67,70],[62,67,70],[60,66,69],[60,66,69],[62,67,70],[63,67,72],[60,66,69],[62,67,70]],
    bass:[[43,38],[43,46],[38,45],[42,38],[43,38],[36,43],[38,42],[43,43]],
    tune:[[67,0,70,0,74,0,73,0],[74,0,70,0,67,0,0,0],[66,0,69,0,72,0,71,0],[72,0,69,0,66,0,0,0],[67,70,74,79,0,77,74,0],[75,0,72,0,67,0,0,0],[66,0,69,0,74,0,72,69],[67,0,0,62,67,0,0,0]],
    beat:[['snap','..x...x.',.22,2],['brush','x.xox.xo',.1,6],['triangle','x...............',.12,8]]},
  // cool jazz. The singer is several cats
  cats:{bpm:98,up:2,swing:.32,comp:'epiano',bassI:'upright',lead:'cat',harm:'vibes',cOn:'...x..x.',bOn:'x.x.x.x.',
    chords:[[58,63,67],[58,63,67],[56,60,65],[58,63,67],[56,60,63],[59,62,65],[58,63,67],[59,62,65]],
    bass:[[36,39,43,46],[48,46,43,39],[41,44,48,44],[36,43,39,37],[44,48,51,48],[43,47,50,47],[36,39,43,42],[43,41,38,35]],
    tune:[[72,0,0,75,0,0,72,0],[0,0,0,0,70,0,67,0],[68,0,0,72,0,0,68,0],[67,0,0,0,0,0,0,0],[75,0,0,72,0,0,68,0],[74,0,0,71,0,0,67,0],[72,0,70,0,67,0,63,0],[67,0,0,0,71,0,0,0]],
    beat:[['ride','x.xox.xo',.12,2],['snap','..x...x.',.18,5]]},
  // the airline's own march, finally played for somebody
  pilot:{bpm:112,up:2.5,swing:0,comp:'accordion2',bassI:'tuba',lead:'trumpet',harm:'vibes',cOn:'..x...x.',bOn:'x...x...',
    chords:[[62,65,70],[62,67,70],[63,67,70],[60,65,69],[62,65,70],[60,66,69],[60,63,69],[62,65,70]],
    bass:[[46,41],[43,38],[39,46],[41,36],[46,41],[38,45],[41,36],[46,46]],
    tune:[[70,0,70,70,74,0,77,0],[79,0,77,0,74,0,0,0],[75,0,75,75,79,0,82,0],[81,0,79,0,77,0,0,0],[82,0,77,0,74,0,77,0],[78,0,81,0,86,0,0,0],[84,0,82,0,79,0,81,0],[82,0,0,77,82,0,0,0]],
    beat:[['snare','x.oxx.oo',.13,2],['kick','x...x...',.4,5],['triangle','x.......',.1,8]]},
};
/* Instruments. Each takes a note and how long it is held. */
const hz=m=>440*2**((m-69)/12);
function tone(m,secs,parts,{a=.02,r=.08,vib=0,rate=5.4,slide=0,drift=0}={}){ // steady sound: a stack of harmonics under one envelope
  const o=buf(secs+r),f=hz(m);let p=0;for(let i=0;i<o.length;i++){const t=i/SR,k=f*(1+vib*Math.min(1,t*3)*Math.sin(TAU*rate*t)-slide*Math.exp(-t/.05));p+=TAU*k/SR;let v=0;for(const[h,g,d=0]of parts)if(k*h<SR/2.3)v+=g*(d?Math.exp(-t/d):1)*Math.sin(p*h+(drift?drift*t*h:0));o[i]=v*Math.min(1,t/a)*Math.min(1,(secs+r-t)/r)}return o}
const reeds=(m,s)=>mix(s+.1,[tone(m,s,[[1,1],[2,.7],[3,.5],[4,.35],[5,.25],[6,.12],[8,.08]],{a:.035}),0,1],[tone(m+.13,s,[[1,.9],[2,.6],[3,.4],[5,.2]],{a:.05}),0,.8]);
function singcat(m,s){const a=buf(Math.min(s,.75)+.1),f0=hz(m),n=hiss(m),L=a.length/SR;let p=0;for(let i=0;i<a.length;i++){const t=i/SR,k=f0*(1-.13*Math.exp(-t/.045)-.05*Math.max(0,(t-L+.16)/.16))*(1+.007*Math.sin(TAU*5.5*t));p=(p+k/SR)%1;a[i]=((p<.6?Math.sin(Math.PI*p/.6)**2:0)-.3+n()*.03)*Math.min(1,t*25,(L-t)*9)}
  const o=t=>Math.sin(Math.PI*Math.min(1,t/L*1.05)),u=buf(L);add(u,biquad(a,'band',t=>520+560*o(t),4));add(u,biquad(a,'band',t=>2100-500*o(t),7),0,.7);add(u,a,0,.12);return u}
const BAND={
  guitar:m=>pluck(m,1.3,m,.42,.993),guitar2:m=>pluck(m-9,1,m,.7,.994),bass:m=>pluck(m,1.1,7,.16,.991),
  saz:m=>pluck(m+12,.8,m,.95,.991),saz2:m=>pluck(m-12,.9,m,.95,.993),uke:m=>pluck(m+12,.45,m,.55,.985),harpsi:m=>mix(.8,[pluck(m,.8,m,.98,.992),0,1],[pluck(m+12,.6,m+1,.98,.99),0,.4]),pizz:m=>pluck(m,.35,m,.3,.972),pizzbass:m=>pluck(m,.6,m,.2,.98),upright:m=>pluck(m,.9,5,.2,.988),
  vibes:m=>vibes(m,1.6),toy:m=>strike(hz(m),[1,2.76,5.4],.22,.7,2,.7),steel:m=>mix(.9,[strike(hz(m),[1,2,3.01,4.1],.28,.9,3,.55),0,1],[tone(m+.09,.5,[[1,.6,.16],[2,.8,.12]],{a:.004}),0,.6]),
  epiano:m=>tone(m,.8,[[1,1,.5],[2,.25,.3],[7,.12,.05]],{a:.004}),synth:m=>biquad(tone(m,.3,[[1,1,.2],[2,.5,.15],[3,.35,.1],[4,.25,.08],[5,.2,.06]],{a:.004}),'low',t=>2600*Math.exp(-t/.12)+500),synthbass:m=>tone(m,.9,[[1,1,.7],[2,.4,.4],[3,.15,.2]],{a:.015}),tuba:m=>tone(m,.32,[[1,1],[2,.6],[3,.35],[4,.15]],{a:.03,r:.1}),
  clarinet:(m,s)=>tone(m,s,[[1,1],[2,.06],[3,.55],[4,.05],[5,.3],[7,.14]],{a:.03,vib:.005,slide:.03}),recorder:(m,s)=>tone(m,s,[[1,1],[2,.12],[3,.1]],{a:.04,vib:.004,slide:.02}),accordion:reeds,accordion2:(m,s)=>reeds(m-12,Math.min(s,.24)),
  organ:(m,s)=>tone(m,s,[[.5,.5],[1,1],[2,.7],[3,.35],[4,.4],[6,.15],[8,.18]],{a:.012,vib:.003,rate:6.2}),theremin:(m,s)=>tone(m,s,[[1,1],[2,.16],[3,.05]],{a:.13,r:.22,vib:.014,rate:5.8,slide:.05}),
  trumpet:(m,s)=>biquad(tone(m,Math.min(s,.7),[[1,.7],[2,1],[3,.9],[4,.6],[5,.45],[6,.3],[7,.2],[8,.12]],{a:.025,vib:.004,slide:.02}),'low',t=>700+3200*Math.min(1,t*18)*Math.exp(-t*.9)),cat:singcat,
};
const HELD=['clarinet','recorder','accordion','accordion2','organ','theremin','trumpet','cat']; // these need to know the length
const KIT={
  shaker:()=>puff(.07,.017,4,'high',5200),clave:()=>strike(2350,BAR,.018,.1,2),woodhi:()=>strike(1180,BAR,.022,.12,3),woodlo:()=>strike(760,BAR,.03,.15,4),kick:()=>thud(130,48,.09,.3),snare:()=>mix(.2,[puff(.18,.045,3,'band',2400,.5),0,1],[thud(230,170,.03,.1),0,.5]),
  brush:()=>puff(.16,.05,9,'band',3600,.5),ride:()=>mix(.5,[strike(3100,[1,1.34,1.79,2.3,2.71],.16,.5,6,.2),0,.5],[puff(.12,.02,7,'high',6000),0,.6]),snap:()=>mix(.16,[puff(.16,.018,5,'band',2100,1.6),0,1],[puff(.05,.006,6,'high',3000),0,.5]),triangle:()=>strike(4180,[1,1.51,2.03],.42,1.2,2,.4),
  sleigh:()=>mix(.3,...[0,.012,.027,.041].map((t,i)=>[strike(3300+i*410,[1,1.72,2.6],.05,.25,i+2,.4),t,.6])),dum:()=>mix(.4,[thud(120,68,.13,.4),0,1],[puff(.05,.008,2,'low',1200),0,.4]),tek:()=>mix(.12,[strike(980,PLATE,.02,.1,3,.3),0,.7],[puff(.06,.01,4,'band',3400,1),0,.8]),blip:()=>tone(91,.05,[[1,1,.03]],{a:.002,r:.03}),
};
const LOUD={cat:.62,theremin:.4,clarinet:.4,organ:.36,accordion:.36,accordion2:.3,trumpet:.36,recorder:.4,bass:.8,upright:.85,pizzbass:.85,tuba:.55,synthbass:.6,synth:.4,harpsi:.42,saz:.42};
const LEAD={vibes:.3,toy:.34,steel:.34};
/* Everything that should start on step n: [key, maker, delay in eighths, loudness]. Used live and for the mixed-down file. */
function arrange(song,L,n){
  const s=SONGS[song],M=s.tune[0].length,B=s.tune.length,bar=(n/M|0)%B,i=n%M,again=(n/(M*B)|0)%2,up=L>=10?2:0,out=[];
  const put=(ins,m,len,g,d=0)=>{const h=HELD.includes(ins),e=30/(s.bpm+L*s.up),sec=h?Math.round(Math.min(len*e*.94,2.2)*20)/20:0;out.push([ins+m+(h?'_'+sec:''),()=>level(BAND[ins](m,sec),LOUD[ins]||.5),d,g])};
  const c=x_(s.cOn)[i],b=x_(s.bOn);
  if(c)(s.arp?[s.chords[bar][[0,1,2,3,2,1,3,2][i]%s.chords[bar].length]]:s.chords[bar]).forEach((m,k)=>put(s.comp,m+up,1,.2*(c===1?1:.75),k*.045));
  if(b[i]){const k=b.slice(0,i).filter(Boolean).length;put(s.bassI,s.bass[bar][k%s.bass[bar].length]+up,1,b[i]===1?.42:.24)}
  const m=s.tune[bar][i],late=s.late||3,late2=s.late2||6;
  if(m){let len=1;for(let k=i+1;k<M+4;k++){if((k<M?s.tune[bar][k]:s.tune[(bar+1)%B][k-M]))break;len++}
    if(L>=late&&(!again||L>=late2))put(s.lead,m+up,Math.min(len,6),LEAD[s.lead]||.3);
    if(L>=9&&i%2===0)put(s.harm,m+(s.harm==='guitar2'?0:-12)+up,Math.min(len,4),.13,s.harm==='guitar2'?.5:0)}
  for(const[k,pat,g,from]of s.beat)if(L>=from){const v=x_(pat)[n%pat.length];if(v)out.push(['k_'+k,()=>level(KIT[k](),k==='kick'||k==='dum'?.8:.4),0,g*v])}
  return out}
const songEighth=(song,L)=>30/(SONGS[song].bpm+L*SONGS[song].up),songLen=song=>SONGS[song].tune.length*SONGS[song].tune[0].length*2;
const lilt=(song,n)=>SONGS[song].tune[0].length%2===0&&n%SONGS[song].tune[0].length%2?SONGS[song].swing:0;
const JAZZ={
  ac:null,out:null,mus:null,room:null,cache:{},timer:0,step:0,next:0,level:1,name:'you',music:true,sfx:true,playing:false,purrer:null,
  wake(){ // Safe to call often. Browsers only let sound start from inside a tap, click or key press.
    try{if(!this.ac){const C=self.AudioContext||self.webkitAudioContext;if(!C)return false;const a=this.ac=new C(),comp=a.createDynamicsCompressor();comp.threshold.value=-14;comp.connect(a.destination);
        this.out=a.createGain();this.out.connect(comp);this.mus=a.createGain();this.mus.gain.value=0;this.mus.connect(comp);
        try{const R=a.sampleRate,n=Math.ceil(.7*R),ib=a.createBuffer(1,n,R),d=ib.getChannelData(0),h=hiss(8),v=a.createConvolver(),w=a.createGain();for(let i=0;i<n;i++)d[i]=h()*Math.exp(-i/R/.13); // the echo must match the device's own sample rate
          v.buffer=ib;w.gain.value=.16;v.connect(w).connect(comp);this.out.connect(v);this.mus.connect(v)}catch{}}
      if(this.ac.state!=='running'){const p=this.ac.resume();p?.catch?.(()=>{});const s=this.ac.createBufferSource();s.buffer=this.ac.createBuffer(1,1,this.ac.sampleRate);s.connect(this.ac.destination);s.start(0)} // one silent sample unlocks older iPhones
      return true}catch{return false}},
  get(key,make){return this.cache[key]??=(()=>{const x=make(),b=this.ac.createBuffer(1,x.length,SR);b.copyToChannel(x,0);return b})()},
  play(name,{at=0,g=1,rate}={}){if(!this.sfx||!this.wake())return;const asked=Date.now(),go=()=>{const k=1+Math.floor(Math.random()*3),s=this.ac.createBufferSource(),v=this.ac.createGain();s.buffer=this.get(name+k,()=>render(name,k));s.playbackRate.value=rate||.96+Math.random()*.08;v.gain.value=g;s.connect(v).connect(this.out);s.start(this.ac.currentTime+at)};
    if(this.ac.state==='running')go();else this.ac.resume()?.then?.(()=>{if(Date.now()-asked<500)go()}).catch?.(()=>{})}, // still locked: play once it opens, never in a pile later
  note(key,make,when,g){const s=this.ac.createBufferSource(),v=this.ac.createGain();s.buffer=this.get(key,make);v.gain.value=g;s.connect(v).connect(this.mus);s.start(when)},
  start(){if(!this.music||this.playing||!this.wake()||this.ac.state!=='running')return;this.playing=true;this.step=0;this.next=this.ac.currentTime+.15;this.mus.gain.setTargetAtTime(.5,this.ac.currentTime,.6);this.loop()},
  stop(){this.playing=false;clearTimeout(this.timer);if(this.ac)this.mus.gain.setTargetAtTime(0,this.ac.currentTime,.12)},
  tune(name){if(name===this.name)return;this.name=name;this.step=0;if(this.playing&&this.ac?.currentTime)this.next=Math.max(this.next,this.ac.currentTime+.4)}, // a new passenger starts their own song
  loop(){if(!this.playing)return;const e=songEighth(this.name,this.level);if(this.next<this.ac.currentTime)this.next=this.ac.currentTime+.05;
    while(this.next<this.ac.currentTime+.35){const n=this.step%songLen(this.name),t=this.next+lilt(this.name,n)*e;
      for(const[k,f,d,g]of arrange(this.name,this.level,n))this.note(k,f,t+d*e+Math.random()*.01,g);
      this.next+=e;this.step++}
    this.timer=setTimeout(()=>this.loop(),90)},
};

/* Safari on some Macs renders Web Audio perfectly and then never sends it to the speakers. Plain sound files do get
   through, so there every effect, and the whole song, is written out as a WAV and played by ordinary audio elements. */
function wavURL(x){const n=x.length,v=new DataView(new ArrayBuffer(44+n*2)),s=(p,t)=>[...t].forEach((c,i)=>v.setUint8(p+i,c.charCodeAt(0)));
  s(0,'RIFF');v.setUint32(4,36+n*2,true);s(8,'WAVEfmt ');v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);v.setUint32(24,SR,true);v.setUint32(28,SR*2,true);v.setUint16(32,2,true);v.setUint16(34,16,true);s(36,'data');v.setUint32(40,n*2,true);
  for(let i=0;i<n;i++)v.setInt16(44+i*2,Math.max(-1,Math.min(1,x[i]))*32767,true);return URL.createObjectURL(new Blob([v],{type:'audio/wav'}))}
const NOTES={};
function songMaker(name,L){ // the same arrangement as JAZZ.loop, mixed down a little at a time so the game never stutters
  const e=songEighth(name,L),N=songLen(name),len=N*e,out=buf(len+1.6),r=dice(L+5);let n=0;
  return{name,level:L,len,x:out,work(ms){const t0=Date.now();while(n<N){for(const[k,f,d,g]of arrange(name,L,n))add(out,NOTES[k]??=f(),n*e+(lilt(name,n)+d)*e+r()*.01,g);n++;if(Date.now()-t0>=ms)break}return n>=N}}}
const song=(name,L)=>{const m=songMaker(name,L);m.work(1e9);return m};
const MACSAFARI=typeof navigator!=='undefined'&&/Macintosh.*Version\/[\d.]+.*Safari/.test(navigator.userAgent)&&!/Chrome|Chromium|Edg|Firefox|CriOS|FxiOS/.test(navigator.userAgent)&&!(navigator.maxTouchPoints>1);
if(MACSAFARI)Object.assign(JAZZ,{
  pool:null,primed:false,urls:{},turn:0,song:null,cur:null,fades:new Map(),
  wake(){if(!this.pool){this.pool=Array.from({length:14},()=>{const a=new Audio();a.preload='auto';a.preservesPitch=a.webkitPreservesPitch=false;return a});this.ac={state:'running'};this.hush=wavURL(buf(.05))}
    if(!this.primed)for(const a of this.pool)if(!a._ok&&a.paused){a.src=this.hush;a.play()?.then(()=>{a._ok=true;this.primed=this.pool.every(b=>b._ok)},()=>{})} // each player has to be allowed once, from a click
    return true},
  tune(name){this.name=name},
  play(name,{at=0,g=1,rate}={}){if(!this.sfx||!this.wake())return;const k=1+Math.floor(Math.random()*3),url=this.urls[name+k]??=wavURL(render(name,k)),go=()=>{if(!this.sfx)return;const P=this.pool,a=P.slice(4).find(b=>b.paused||b.ended)||P[4+this.turn++%(P.length-4)];a.src=url;a.volume=Math.min(1,g*.95);a.playbackRate=rate||.96+Math.random()*.08;a.play()?.then(()=>{a._ok=true},()=>{})};
    at?setTimeout(go,at*1000):go()},
  fade(a,to,ms){clearInterval(this.fades.get(a));const from=a.volume,t0=Date.now();this.fades.set(a,setInterval(()=>{const k=Math.min(1,(Date.now()-t0)/ms);a.volume=from+(to-from)*k;if(k===1){clearInterval(this.fades.get(a));if(!to)a.pause()}},40))},
  start(){if(!this.music||this.playing||!this.wake())return;this.playing=true;this.song=null;this.loop()},
  stop(){this.playing=false;clearTimeout(this.timer);if(this.pool)for(const a of this.pool.slice(0,4))if(!a.paused)this.fade(a,0,250)},
  begin(first){const a=this.pool.slice(0,4).find(b=>b!==this.cur&&b.paused)||this.pool[0];clearInterval(this.fades.get(a));a.src=this.song.url;a.playbackRate=1;a.volume=first?0:.55;const p=a.play();if(first)this.fade(a,.55,900);this.cur=a;
    p?.then(()=>{a._ok=true},()=>{if(this.cur===a){this.playing=false;this.primed=false;a._ok=false}})}, // not allowed yet: the next click tries again
  loop(){if(!this.playing)return;
    const right=o=>o&&o.level===this.level&&o.name===this.name;
    if(!right(this.song)){if(!right(this.job))this.job=songMaker(this.name,this.level);
      if(!this.job.work(9)){if(this.song&&this.cur&&this.cur.currentTime>=this.song.len-.045)this.begin(false);this.timer=setTimeout(()=>this.loop(),12);return}
      const old=this.cur,s=this.job;this.job=null;if(this.song)URL.revokeObjectURL(this.song.url);this.song={level:s.level,name:s.name,len:s.len,url:wavURL(s.x)};if(old&&!old.paused)this.fade(old,0,700);this.begin(true)}
    else if(this.cur&&this.cur.currentTime>=this.song.len-.045)this.begin(false); // the next lap starts under the ringing of the last one
    const left=this.cur?this.song.len-this.cur.currentTime:1;this.timer=setTimeout(()=>this.loop(),left<.4?Math.max(4,(left-.03)*1000):200)},
});
