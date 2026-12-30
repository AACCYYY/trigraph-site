import time,json,base64
from selenium import webdriver
from selenium.webdriver.common.by import By
for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1200,900);d.get('http://localhost:8080/');time.sleep(2)
d.set_script_timeout(60)
d.execute_script("window.__s=[];const O=URL.createObjectURL;URL.createObjectURL=b=>{if(/svg/.test(b.type))window.__svg=b;return O.call(URL,b)}")
d.execute_async_script("const cb=arguments[0];__pic(false).then(cb,cb)")
J="""const cb=arguments[0];(async()=>{const o={};const t=await __svg.text();const load=async x=>{const i=new Image();i.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(x);await new Promise((r,j)=>{i.onload=r;i.onerror=j});return i};
const tryit=async(n,size,opt,f)=>{const c=document.createElement('canvas');c.width=c.height=size;const g=c.getContext('2d',opt);await f(g,size);let l;try{l=c.toDataURL('image/png').length}catch(e){l=e.name}const b=await new Promise(r=>{try{c.toBlob(r,'image/png')}catch(e){r({size:e.name})}});o[n]=l+' / '+(b&&b.size)};
const full=await load(t),nopat=await load(t.replace(/<path fill="url[^>]*>/g,'')),small=await load('<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100"><rect width="90" height="90" fill="red"/></svg>');
await tryit('plain rect',1080,{},g=>g.fillRect(9,9,99,99));await tryit('text',1080,{},g=>g.fillText('hi',9,99));await tryit('small svg',1080,{},g=>g.drawImage(small,0,0));
await tryit('full',1080,{},g=>g.drawImage(full,0,0));await tryit('full software',1080,{willReadFrequently:true},g=>g.drawImage(full,0,0));await tryit('no grain',1080,{},g=>g.drawImage(nopat,0,0));await tryit('no grain software',1080,{willReadFrequently:true},g=>g.drawImage(nopat,0,0));await tryit('full sized args software',1080,{willReadFrequently:true},g=>g.drawImage(full,0,0,1080,1080));
cb(o)})().catch(e=>cb(String(e)))"""
print('R',json.dumps(d.execute_async_script(J)))
b=d.execute_async_script("""const cb=arguments[0];__svg.text().then(async t=>{const i=new Image();i.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(t);await new Promise(r=>i.onload=r);document.body.innerHTML='';document.body.append(i);i.style.width='700px';cb(1)})""");time.sleep(1.5)
d.save_screenshot('s.png')
d.quit()
import subprocess;subprocess.run(['sips','-s','format','jpeg','-Z','900','s.png','--out','s.jpg'],capture_output=True)
print('IMG',base64.b64encode(open('s.jpg','rb').read()).decode())
