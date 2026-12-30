import time,json,base64
from selenium import webdriver
from selenium.webdriver.common.by import By
for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1200,900);d.get('http://localhost:8080/');time.sleep(2)
d.set_script_timeout(60)
W="""window.__s=[];const O=URL.createObjectURL;URL.createObjectURL=b=>{const u=O.call(URL,b);__s.push([b.type,b.size,u]);if(/svg/.test(b.type))window.__svg=b;return u}"""
d.execute_script(W)
print('R',json.dumps(d.execute_async_script("""const cb=arguments[0],t=performance.now();const lim=setTimeout(()=>cb({hang:true,s:__s}),45000);
__pic(false).then(b=>{clearTimeout(lim);cb({ok:b&&b.size,ms:Math.round(performance.now()-t)})},e=>{clearTimeout(lim);cb({err:String(e&&e.name||e)+' '+(e&&e.message||e&&e.type),ms:Math.round(performance.now()-t)})})""")))
print('R xml',json.dumps(d.execute_async_script("""const cb=arguments[0];__svg.text().then(t=>{const x=new DOMParser().parseFromString(t,'image/svg+xml').querySelector('parsererror');cb({size:t.length,bad:x&&x.textContent.slice(0,200)})})""")))
print('R dataurl',json.dumps(d.execute_async_script("""const cb=arguments[0],t0=performance.now();setTimeout(()=>cb('timeout'),30000);__svg.text().then(t=>{const i=new Image();i.onload=()=>{const c=document.createElement('canvas');c.width=c.height=1080;c.getContext('2d').drawImage(i,0,0);let r;try{r=c.toDataURL('image/jpeg',.6).length}catch(e){r=e.name}cb({ms:Math.round(performance.now()-t0),r})};i.onerror=()=>cb('error');i.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(t)})""")))
d.quit()
