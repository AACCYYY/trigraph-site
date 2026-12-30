import time,json,sys
exec(open('t.py').read().split('for page in')[0])
from selenium.webdriver.safari.options import Options
from selenium.webdriver.common.actions.pointer_input import PointerInput
from selenium.webdriver.common.actions.action_builder import ActionBuilder
o=Options();o.set_capability('platformName','iOS');o.set_capability('safari:useSimulator',True);o.set_capability('safari:deviceType','iPhone')
import subprocess
subprocess.run(['xcrun','simctl','openurl','booted','http://localhost:8080/']);time.sleep(45)
for n in range(4):
    try:d=webdriver.Safari(options=o);break
    except Exception as e:print('retry',n,str(e)[:120]);time.sleep(25)
def touch(*a):
    try:_t(*a)
    except Exception as e:print('touch failed',a,str(e)[:80])
def _t(x,y,x2=None,y2=None):
    a=ActionBuilder(d,mouse=PointerInput('touch','f'));p=a.pointer_action;p.move_to_location(int(x),int(y));p.pointer_down();p.pause(.08)
    if x2 is not None:
        for k in range(1,6):p.move_to_location(int(x+(x2-x)*k/5),int(y+(y2-y)*k/5));p.pause(.05)
    p.pointer_up();a.perform()
C="const r=document.querySelector(arguments[0]).getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]"
for page in ['','new.html']:
    d.get('http://localhost:8080/'+page);time.sleep(4);print('===== iPhone',page or 'live version',d.execute_script('return navigator.userAgent')[:90])
    d.execute_script(WRAP)
    d.execute_script('scrollTo(0,230)');time.sleep(.5);print('view',d.execute_script('return [innerWidth,innerHeight,scrollY]'))
    b=d.execute_script(C,'#plate');q=d.execute_script(C,'.tees .hit rect');z=d.execute_script(C,'#zip');g=d.execute_script(C,'#cells')
    touch(q[0],q[1],g[0],g[1]);time.sleep(1.5);print('drag',json.dumps(d.execute_script(PROBE)))
    for i in range(2):touch(*b);time.sleep(1.6);print('tap',i+1,json.dumps(d.execute_script(PROBE)))
    touch(*z);time.sleep(1.5);print('zip',json.dumps(d.execute_script(PROBE)))
d.quit()
