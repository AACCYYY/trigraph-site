import time,json,base64
from selenium import webdriver
from selenium.webdriver.common.by import By
for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1200,900);d.get('http://localhost:8080/');time.sleep(2)
d.execute_script("document.querySelector('#stay').click()");time.sleep(4)
print('R',json.dumps(d.execute_script("const i=document.querySelector('#picI');return {shown:!i.hidden,w:i.naturalWidth,file:shotInfo(),share:!!(navigator.canShare),save:!document.querySelector('#save').disabled};function shotInfo(){return i.src.slice(0,30)}")))
d.set_script_timeout(20)
b=d.execute_async_script("const cb=arguments[0];const i=document.querySelector('#picI'),c=document.createElement('canvas');c.width=c.height=540;c.getContext('2d').drawImage(i,0,0,540,540);cb(c.toDataURL('image/jpeg',.6))")
print('IMG',b.split(',')[1]);d.quit()
