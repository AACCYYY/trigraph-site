import time,json
from selenium import webdriver
from selenium.webdriver.common.action_chains import ActionChains
from selenium.webdriver.common.by import By
# listen to what actually reaches the speakers: tap every connection to the destination
TAP="""window.__p=[];const o=AudioNode.prototype.connect;AudioNode.prototype.connect=function(n,...r){if(n instanceof AudioDestinationNode&&!(this instanceof AnalyserNode)){const a=this.context.createAnalyser();a.fftSize=32768;o.call(this,a);__p.push([this.constructor.name,a])}return o.call(this,n,...r)}"""
P="""return {state:JAZZ.ac&&JAZZ.ac.state,playing:JAZZ.playing,vol:JAZZ.mus&&JAZZ.mus.gain.value,taps:__p.map(([n,a])=>{const d=new Float32Array(32768);a.getFloatTimeDomainData(d);let p=0,bad=0;for(const v of d){if(!isFinite(v))bad++;p=Math.max(p,Math.abs(v)||0)}return n+' '+p.toFixed(3)+' bad '+bad})}"""

for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1300,900);d.get('http://localhost:8080/');time.sleep(2);d.execute_script(TAP)
el=d.find_element(By.CSS_SELECTOR,'.tees .hit rect');g=d.find_element(By.CSS_SELECTOR,'#cells')
ActionChains(d).move_to_element(el).click_and_hold().move_to_element(g).release().perform()
for i in range(6):time.sleep(1.2);print('R drag only',json.dumps(d.execute_script(P)))
d.quit()
