import time,json
from selenium import webdriver
from selenium.webdriver.common.action_chains import ActionChains
from selenium.webdriver.common.by import By
P="""return {mode:MACSAFARI,playing:JAZZ.playing,primed:JAZZ.primed,ok:JAZZ.pool&&JAZZ.pool.filter(a=>a._ok).length,rej:window.__r,music:JAZZ.pool&&JAZZ.pool.slice(0,4).map(a=>a.paused?'-':a.currentTime.toFixed(2)+'@'+a.volume.toFixed(2)).join(' '),fx:window.__n}"""
W="""window.__r=[];window.__n=0;const o=HTMLMediaElement.prototype.play;HTMLMediaElement.prototype.play=function(){const p=o.call(this);p.then(()=>{if(this.src!==JAZZ.hush)__n++},e=>__r.push(e.name));return p}"""
for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1300,900);d.get('http://localhost:8080/');time.sleep(2);d.execute_script(W)
def show(t):print('R',t,json.dumps(d.execute_script(P)))
g=d.find_element(By.CSS_SELECTOR,'#cells')
def drag(q,dx):ActionChains(d).move_to_element(d.find_element(By.CSS_SELECTOR,q+' .hit rect')).click_and_hold().move_to_element_with_offset(g,dx,0).release().perform()
drag('.tees',-120);time.sleep(1.5);show('first drag')
drag('.book',60);time.sleep(1.5);show('second drag')
d.execute_script("JAZZ.cur.currentTime=JAZZ.song.len-1.5")
for i in range(6):time.sleep(.4);show('seam')
d.execute_script("setTimeout(()=>{JAZZ.level=7},100);setTimeout(()=>{JAZZ.play('zip');JAZZ.play('agent3',{at:.2})},900)");time.sleep(2.5);show('rule change + effects with no click')
d.execute_script("document.querySelector('#soundB').click()");time.sleep(.6);show('music off')
d.quit()
