import sys,time,json,glob
from selenium import webdriver
from selenium.webdriver.common.action_chains import ActionChains
from selenium.webdriver.common.by import By
PROBE="""try{const a=JAZZ.ac;if(!a)return {ac:null,cls:typeof AudioContext};
 if(!window.__an){window.__an=a.createAnalyser();__an.fftSize=32768;JAZZ.out&&JAZZ.out.connect(__an);JAZZ.mus&&JAZZ.mus.connect(__an);}
 const d=new Float32Array(32768);__an.getFloatTimeDomainData(d);let p=0;for(const v of d)p=Math.max(p,Math.abs(v));
 return {state:a.state,rate:a.sampleRate,t:+a.currentTime.toFixed(2),out:!!JAZZ.out,mus:!!JAZZ.mus,room:!!JAZZ.room,playing:JAZZ.playing,step:JAZZ.step,cache:Object.keys(JAZZ.cache).length,peak:+p.toFixed(3),errs:window.__e||[]}}catch(e){return 'ERR '+e}"""
WRAP="""window.__e=[];addEventListener('error',e=>__e.push(e.message));addEventListener('unhandledrejection',e=>__e.push('rej '+e.reason));
for(const k of['wake','play','start','loop','get']){const f=JAZZ[k];JAZZ[k]=function(...a){try{return f.apply(this,a)}catch(e){__e.push(k+': '+e);throw e}}}
const P=(self.AudioContext).prototype,B=(self.BaseAudioContext||self.AudioContext).prototype;
const dsc=Object.getOwnPropertyDescriptor(ConvolverNode.prototype,'buffer');Object.defineProperty(ConvolverNode.prototype,'buffer',{get:dsc.get,set(v){try{dsc.set.call(this,v)}catch(e){__e.push('convolver: '+e);throw e}}});"""
for page in ['', 'new.html']:
    if page and not glob.glob('site/new.html'): continue
    d=webdriver.Safari();d.set_window_size(1200,900)
    d.get('http://localhost:8080/'+page);time.sleep(2)
    print('=====',page or 'live version',d.execute_script('return navigator.userAgent'))
    d.execute_script(WRAP);print('before',d.execute_script(PROBE))
    el=d.find_element(By.CSS_SELECTOR,'#plate')
    for i in range(3):
        ActionChains(d).move_to_element(el).click().perform();time.sleep(1.5);print('click',i+1,json.dumps(d.execute_script(PROBE)))
    b=d.find_element(By.CSS_SELECTOR,'#zip');ActionChains(d).move_to_element(b).click().perform();time.sleep(1.2);print('zip',json.dumps(d.execute_script(PROBE)))
    time.sleep(3);print('later',json.dumps(d.execute_script(PROBE)));d.quit();time.sleep(1)
