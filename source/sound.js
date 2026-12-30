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
const PEAK={belt:.26,scan:.26,ding:.42,purr:.3,plane:.4,pick:.3,turn:.28,no:.42,meow:.4,mrrp:.35,zip:.5,zipq:.5,foam:.4,brush:.3,squirt:.4};
const render=(n,seed=1)=>level(RECIPES[n](seed*11),PEAK[n]||(n.startsWith('agent')?.4:.62));
const VOICE={tees:'soft',jeans:'soft',jacket:'soft',sun:'tooth'};
for(const[k,v]of Object.entries({globe:'pickles mirror frame helmet cubes',shoes:'boots mboots rocks rock coal',umbrella:'broom wand flag candle whisk saw thermos pan keys fork',laptop:'robot fan jet laser headset',shampoo:'oil sauce juice coffee pops ball',pouch:'hanky carton fakeid cards plane',book:'manual half1 half2 borek crayons cheese dino garlic plant carrots fish tophat pcap'}))for(const i of v.split(' '))VOICE[i]=k;
const voiceOf=id=>VOICE[id]||(RECIPES[id]?id:ITEMS[id]?.soft?'soft':'book');

/* Hold music. Eight bars in F, plucked strings, and one more instrument every rule or two. */
const SONG={ // chord tones (guitar), bass root + fifth, and the tune in eighth notes (0 = rest)
  chords:[[57,60,64,67],[54,60,63,69],[53,58,62,65],[52,58,62,67],[55,60,64,67],[54,60,63,66],[53,58,62,65],[57,60,62,65]],
  bass:[[41,48],[38,45],[43,38],[36,43],[45,40],[38,45],[43,36],[41,36]],
  tune:[[69,0,72,0,76,0,0,72],[75,0,74,72,0,69,66,0],[67,0,70,0,74,0,0,70],[72,0,0,70,0,67,64,0],[69,0,67,0,64,0,0,67],[66,0,69,0,72,0,75,0],[74,0,70,0,76,0,74,70],[69,0,0,0,0,72,0,0]],
  comp:[1,0,0,1,0,0,1,0]};
const JAZZ={
  ac:null,out:null,mus:null,room:null,cache:{},timer:0,step:0,next:0,level:1,music:true,sfx:true,playing:false,purrer:null,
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
  loop(){if(!this.playing)return;const up=this.level>=10?2:0,eighth=30/(92+this.level*3.500);if(this.next<this.ac.currentTime)this.next=this.ac.currentTime+.05;
    while(this.next<this.ac.currentTime+.35){const n=this.step%64,bar=n>>3,i=n%8,L=this.level,t=this.next+(i%2?eighth*.1:0),hum=()=>Math.random()*.012;
      if(SONG.comp[i])SONG.chords[bar].forEach((m,k)=>this.note('g'+(m+up),()=>level(pluck(m+up,1.3,m,.42,.993),.5),t+k*.011+hum(),i?.15:.2));
      if(i===0||i===3||i===4)this.note('b'+(SONG.bass[bar][i===0?0:1]+up),()=>level(pluck(SONG.bass[bar][i===0?0:1]+up,1.1,7,.16,.991),.8),t+hum(),i===3?.24:.42);
      if(L>=2)this.note('sh'+i%2,()=>level(puff(.07,i%2?.012:.022,4+i,'high',5200),.4),t+hum(),i%2?.09:.15);
      const m=SONG.tune[bar][i];if(L>=4&&m&&(n+64*(this.step>>6&1)<64||L>=6))this.note('v'+(m+up),()=>level(vibes(m+up,1.6),.5),t+hum(),.3);
      if(L>=7&&[0,3,6,10,12].includes(n%16))this.note('cl',()=>level(strike(2350,BAR,.018,.1,2),.4),t,.13);
      if(L>=9&&m&&i%2===0)this.note('h'+(m-9+up),()=>level(pluck(m-9+up,1,m,.7,.994),.5),t+eighth*.5,.14);
      this.next+=eighth;this.step++}
    this.timer=setTimeout(()=>this.loop(),90)},
};

/* Safari on some Macs renders Web Audio perfectly and then never sends it to the speakers. Plain sound files do get
   through, so there every effect, and the whole song, is written out as a WAV and played by ordinary audio elements. */
function wavURL(x){const n=x.length,v=new DataView(new ArrayBuffer(44+n*2)),s=(p,t)=>[...t].forEach((c,i)=>v.setUint8(p+i,c.charCodeAt(0)));
  s(0,'RIFF');v.setUint32(4,36+n*2,true);s(8,'WAVEfmt ');v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);v.setUint32(24,SR,true);v.setUint32(28,SR*2,true);v.setUint16(32,2,true);v.setUint16(34,16,true);s(36,'data');v.setUint32(40,n*2,true);
  for(let i=0;i<n;i++)v.setInt16(44+i*2,Math.max(-1,Math.min(1,x[i]))*32767,true);return URL.createObjectURL(new Blob([v],{type:'audio/wav'}))}
const NOTES={};
function song(L){ // the same arrangement as JAZZ.loop, mixed down: 16 bars plus the ring of the last notes
  const e=30/(92+L*3.500),up=L>=10?2:0,len=128*e,out=buf(len+1.6),N=(k,f)=>NOTES[k]??=f(),put=(b,t,g)=>add(out,b,Math.max(0,t),g),r=dice(L+5);
  for(let n=0;n<128;n++){const bar=(n>>3)%8,i=n%8,t=n*e+(i%2?e*.1:0),hum=()=>r()*.012,m=SONG.tune[bar][i];
    if(SONG.comp[i])SONG.chords[bar].forEach((c,k)=>put(N('g'+(c+up),()=>level(pluck(c+up,1.3,c,.42,.993),.5)),t+k*.011+hum(),i?.15:.2));
    if(i===0||i===3||i===4){const b=SONG.bass[bar][i===0?0:1]+up;put(N('b'+b,()=>level(pluck(b,1.1,7,.16,.991),.8)),t+hum(),i===3?.24:.42)}
    if(L>=2)put(N('sh'+i%2,()=>level(puff(.07,i%2?.012:.022,4+i,'high',5200),.4)),t+hum(),i%2?.09:.15);
    if(L>=4&&m&&(n<64||L>=6))put(N('v'+(m+up),()=>level(vibes(m+up,1.6),.5)),t+hum(),.3);
    if(L>=7&&[0,3,6,10,12].includes(n%16))put(N('cl',()=>level(strike(2350,BAR,.018,.1,2),.4)),t,.13);
    if(L>=9&&m&&i%2===0)put(N('h'+(m-9+up),()=>level(pluck(m-9+up,1,m,.7,.994),.5)),t+e*.5,.14)}
  return{x:out,len}}
const MACSAFARI=typeof navigator!=='undefined'&&/Macintosh.*Version\/[\d.]+.*Safari/.test(navigator.userAgent)&&!/Chrome|Chromium|Edg|Firefox|CriOS|FxiOS/.test(navigator.userAgent)&&!(navigator.maxTouchPoints>1);
if(MACSAFARI)Object.assign(JAZZ,{
  pool:null,primed:false,urls:{},turn:0,song:null,cur:null,fades:new Map(),
  wake(){if(!this.pool){this.pool=Array.from({length:14},()=>{const a=new Audio();a.preload='auto';a.preservesPitch=a.webkitPreservesPitch=false;return a});this.ac={state:'running'};this.hush=wavURL(buf(.05))}
    if(!this.primed)for(const a of this.pool)if(!a._ok&&a.paused){a.src=this.hush;a.play()?.then(()=>{a._ok=true;this.primed=this.pool.every(b=>b._ok)},()=>{})} // each player has to be allowed once, from a click
    return true},
  play(name,{at=0,g=1,rate}={}){if(!this.sfx||!this.wake())return;const k=1+Math.floor(Math.random()*3),url=this.urls[name+k]??=wavURL(render(name,k)),go=()=>{if(!this.sfx)return;const P=this.pool,a=P.slice(4).find(b=>b.paused||b.ended)||P[4+this.turn++%(P.length-4)];a.src=url;a.volume=Math.min(1,g*.95);a.playbackRate=rate||.96+Math.random()*.08;a.play()?.then(()=>{a._ok=true},()=>{})};
    at?setTimeout(go,at*1000):go()},
  fade(a,to,ms){clearInterval(this.fades.get(a));const from=a.volume,t0=Date.now();this.fades.set(a,setInterval(()=>{const k=Math.min(1,(Date.now()-t0)/ms);a.volume=from+(to-from)*k;if(k===1){clearInterval(this.fades.get(a));if(!to)a.pause()}},40))},
  start(){if(!this.music||this.playing||!this.wake())return;this.playing=true;this.song=null;this.loop()},
  stop(){this.playing=false;clearTimeout(this.timer);if(this.pool)for(const a of this.pool.slice(0,4))if(!a.paused)this.fade(a,0,250)},
  begin(first){const a=this.pool.slice(0,4).find(b=>b!==this.cur&&b.paused)||this.pool[0];clearInterval(this.fades.get(a));a.src=this.song.url;a.playbackRate=1;a.volume=first?0:.55;const p=a.play();if(first)this.fade(a,.55,900);this.cur=a;
    p?.then(()=>{a._ok=true},()=>{if(this.cur===a){this.playing=false;this.primed=false;a._ok=false}})}, // not allowed yet: the next click tries again
  loop(){if(!this.playing)return;
    if(!this.song||this.song.level!==this.level){const old=this.cur;if(this.song)URL.revokeObjectURL(this.song.url);const s=song(this.level);this.song={level:this.level,len:s.len,url:wavURL(s.x)};if(old&&!old.paused)this.fade(old,0,700);this.begin(true)}
    else if(this.cur&&this.cur.currentTime>=this.song.len-.045)this.begin(false); // the next lap starts under the ringing of the last one
    const left=this.cur?this.song.len-this.cur.currentTime:1;this.timer=setTimeout(()=>this.loop(),left<.4?Math.max(4,(left-.03)*1000):200)},
});
