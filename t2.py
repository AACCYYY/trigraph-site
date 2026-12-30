import time,json,base64
from selenium import webdriver
from selenium.webdriver.common.by import By
for n in range(4):
    try:d=webdriver.Safari();break
    except Exception as e:print('R retry');time.sleep(8)
d.set_window_size(1200,900);d.get('http://localhost:8080/');time.sleep(2)
d.set_script_timeout(30)
d.execute_script("document.querySelector('#stay').click()");time.sleep(5)
print('R',json.dumps(d.execute_script("const i=document.querySelector('#picI');return {shown:!i.hidden,w:i.naturalWidth,canShareFile:navigator.canShare&&navigator.canShare({files:[new File([1],'a.png',{type:'image/png'})]}),button:!document.querySelector('#save').disabled}")))
b=d.execute_script("const i=document.querySelector('#picI'),c=document.createElement('canvas');c.width=c.height=480;c.getContext('2d',{willReadFrequently:true}).drawImage(i,0,0,480,480);return c.toDataURL('image/jpeg',.6)").split(',')[1]
for k in range(0,len(b),1000):print('IMG',b[k:k+1000])
d.quit()
