import time,json,sys,os
from selenium import webdriver
from selenium.webdriver.safari.options import Options
from selenium.webdriver.common.actions.pointer_input import PointerInput
from selenium.webdriver.common.actions.action_builder import ActionBuilder
WANT=['start','daily-5','daily-end','snow-2','snow-agent','snow-board','astro-6','you-1','kid-board'];IOS=sys.argv[1]=='ios';KIND='touch' if IOS else 'mouse';os.makedirs('shots',exist_ok=True)
o=Options()
if IOS:
    o.set_capability('platformName','iOS');o.set_capability('safari:useSimulator',True);o.set_capability('safari:deviceType','iPhone')
d=None
for n in range(4):
    try:d=webdriver.Safari(options=o);break
    except Exception as e:print('retry',n,str(e)[:160]);time.sleep(20)
if not d:sys.exit('no browser')
if not IOS:d.set_window_size(1240,900)
J=d.execute_script
d.get('http://localhost:8080/');time.sleep(3);print(sys.argv[1],J('return navigator.userAgent'),J('return [innerWidth,innerHeight]'))
def seed(mute):
    J("localStorage['onebag.v1']=JSON.stringify({lang:'en',mute:%d,BOOK:{saves:{},done:{},day:{}}})"%mute)
HOOK="window.__e=window.__e||[];if(!window.__h){window.__h=1;addEventListener('error',e=>__e.push(e.message));addEventListener('unhandledrejection',e=>__e.push('p:'+e.reason))}"
import base64,subprocess
def shot(n):
    f='shots/%s-%s.png'%(sys.argv[1],n)
    try:
        d.save_screenshot(f)
        if n in WANT:
            subprocess.run(['sips','-Z','900','-s','format','jpeg','-s','formatOptions','45',f,'--out','x.jpg'],capture_output=True);b=base64.b64encode(open('x.jpg','rb').read()).decode()
            for k in range(0,len(b),3000):print('IMG',n,b[k:k+3000])
    except Exception as e:print('shot',e)
def st():return J("dispatchEvent(new Event('pagehide'));return JSON.parse(localStorage['onebag.v1']).S")
def fake(x,y,x2,y2):
    d.execute_async_script('''const[x,y,X,Y,cb]=arguments,T=document.elementFromPoint(x,y);const f=(n,a,b,t)=>t.dispatchEvent(new PointerEvent(n,{bubbles:true,cancelable:true,composed:true,pointerId:7,pointerType:'touch',isPrimary:true,button:n==='pointermove'?-1:0,buttons:n==='pointerup'?0:1,clientX:a,clientY:b}));
    f('pointerdown',x,y,T);let i=0;const k=setInterval(()=>{i++;f('pointermove',x+(X-x)*i/6,y+(Y-y)*i/6,T);if(i===6){clearInterval(k);setTimeout(()=>{f('pointerup',X,Y,T);setTimeout(()=>cb(1),60)},60)}},25)''',x,y,x2,y2)
def drag(x,y,x2,y2):
    if IOS:return fake(x,y,x2,y2)
    a=ActionBuilder(d,mouse=PointerInput(KIND,'p'));p=a.pointer_action;p.move_to_location(int(x),int(y));p.pointer_down();p.pause(.05)
    for k in range(1,7):p.move_to_location(int(x+(x2-x)*k/6),int(y+(y2-y)*k/6));p.pause(.03)
    p.pause(.05);p.pointer_up();a.perform()
SOLVE="""const s=arguments[0];if(TRIP.daily)return TRIP.sol;const L=s.level,ids=IDS.filter(i=>ITEMS[i].from<=L&&!ITEMS[i].opt),o=s.trip==='you'?solve(L,s.cat,{},3e6):decode(ids,SOLS[s.trip][s.cat?s.cat.r+','+s.cat.c:'-'][L]);
if(ruleFull(L)&&s.trip!=='you'){const m=topMap({level:L,cat:s.cat,at:o}),k=IDS.filter(i=>ITEMS[i].opt);let n=0;for(let r=0;r<rowsAt(L);r++)for(let c=0;c<8;c++)if(!m[r+','+c])o[k[n++]]={w:'bag',r,c,rot:0}}return o;function ruleFull(L){return TRIP.rules.slice(0,L).some(r=>r[0]==='full')}"""
def trip(T,upto=99):
    J("document.querySelector('#boardB').click()");time.sleep(.8);shot(T+'-board');J("document.querySelector(arguments[0]).click()",'#daily' if T=='daily' else '[data-go=%s]'%T);time.sleep(1)
    N=J('return LAST');bad=0
    while True:
        s=st();L=s['level'];sol=J(SOLVE,s)
        # clear the bag with the game's own undo-free route: every packed thing back on the bed
        for i,p in s['at'].items():
            if p['w'] in('bag','pouch'):J("const e=document.querySelector('.piece.'+arguments[0]);e.focus({preventScroll:true});e.dispatchEvent(new KeyboardEvent('keydown',{key:'Backspace',bubbles:true}))",i)
        J("let b;while(b=document.querySelector('#worn button'))b.click()");time.sleep(.5)
        for i in sorted(sol,key=lambda i:(-2 if sol[i]['w']=='me' else -1 if i=='pouch' else 0)):
            q=sol[i];cur=st()['at'][i];turns=0 if q['w']=='me' else (q['rot']-cur['rot'])%4
            for _ in range(turns):J("const e=document.querySelector('.piece.'+arguments[0]);e.focus({preventScroll:true});e.dispatchEvent(new KeyboardEvent('keydown',{key:'r',bubbles:true}))",i);time.sleep(.05)
            time.sleep(.35);J("const f=document.querySelector('.piece.'+arguments[0]+' .hit rect').getBoundingClientRect(),c=document.querySelector('#cells').getBoundingClientRect();if(f.bottom>innerHeight-10)scrollBy(0,f.bottom-innerHeight+60)",i);time.sleep(.15)
            g=J("""const[i,q,sol]=arguments,H=[...document.querySelectorAll('.piece.'+i+' .hit rect')].map(r=>r.getBoundingClientRect()),r=document.querySelector('#cells').getBoundingClientRect(),u=r.width/8,m=document.querySelector('#meArt').getBoundingClientRect();
            const x0=Math.min(...H.map(a=>a.left)),x1=Math.max(...H.map(a=>a.right)),y0=Math.min(...H.map(a=>a.top)),y1=Math.max(...H.map(a=>a.bottom)),a=H[0],sx=a.x+a.width/2,sy=a.y+a.height/2,k=a.width/u;
            if(q.w==='me')return[sx,sy,m.x+m.width/2,m.y+m.height/2];const b=turn(i,q.rot),o=q.w==='pouch'?sol.pouch:{r:0,c:0};
            return[sx,sy,r.x+(o.c+q.c+b.w/2)*u+(sx-(x0+x1)/2)/k,r.y+(o.r+q.r+b.h/2)*u+(sy-(y0+y1)/2)/k]""",i,q,sol)
            if KIND=='touch' :g[3]+=J("return document.querySelector('#cells').getBoundingClientRect().width/8*.9") # held things float above the finger
            drag(*g);time.sleep(.2);now=st()['at'][i]
            if now['w']!=q['w'] or now.get('r')!=q.get('r') or now.get('c')!=q.get('c'):bad+=1;print('  MISS',T,L,i,'wanted',q,'got',now)
        shot('%s-%d'%(T,L));J("scrollTo(0,0);document.querySelector('#zip').click()")
        if L>=N:
            for _ in range(20):
                time.sleep(.5)
                if J("return !document.querySelector('#end').hidden"):break
            time.sleep(3.5);shot(T+'-end');print(T,'END',J("return [document.querySelector('#endT').textContent,document.querySelector('#picI').naturalWidth,!document.querySelector('#save').disabled,document.querySelector('#share').textContent]"),'misses',bad,'errors',J('return window.__e||[]'));J("document.querySelector('#next').click()");time.sleep(.3);J("document.querySelector('#close').click()");return
        ok=False
        for _ in range(24):
            time.sleep(.5)
            if J("return document.querySelector('#scan').classList.contains('told')"):ok=True;break
        if not ok:print(T,'STUCK at',L,J("return document.querySelector('#plate').textContent"));shot(T+'-stuck');return
        if L==1:shot(T+'-agent')
        J("document.querySelector('#reply').click()");time.sleep(1.8)
        if L>=upto:print(T,'reached rule',L+1,'misses',bad,'errors',J('return window.__e||[]'),'sideways',J('return document.documentElement.scrollWidth-innerWidth'));return
seed(2 if IOS else 0);d.get('http://localhost:8080/?v=2');time.sleep(3);J(HOOK);shot('start')
trip('daily')
trip('snow') if not IOS else (trip('snow',3),trip('you',2))
if not IOS:trip('astro')
print('sound state',J("try{return typeof MACSAFARI!=='undefined'}catch(e){return 'hidden'}"));d.quit()
