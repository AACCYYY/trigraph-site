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
    beat:[['dum','x...x....',.5,2],['tek','..x...x.o',.3,2],['shaker','oooooooox',.09,7]]},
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
