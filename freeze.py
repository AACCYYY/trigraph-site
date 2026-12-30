import time,sys
sys.argv=['x','ios']
src=open('play.py').read().split("seed(2 if IOS")[0].replace('    if IOS:return fake(x,y,x2,y2)\n','');exec(src)
from selenium.webdriver.remote.client_config import ClientConfig
d.command_executor._client_config.timeout=25
def beats(t0,name):
    B=[l.split(' ',1) for l in open('beats.txt')] if os.path.exists('beats.txt') else [];after=[b for b in B if float(b[0])>t0+6];print('BEATS',name,'signals 6s or more after the touch:',len(after),after[-1][1].strip() if after else '-')
for name,url in[('blank','blank.html'),('game','beat.html?beat')]:
    try:
        d.get('http://localhost:8080/'+url);time.sleep(4)
        if name=='game':seed(2);d.get('http://localhost:8080/'+url+'2');time.sleep(4)
        p=[200,300,200,200] if name=='blank' else J("const a=document.querySelector('.piece.tees .hit rect').getBoundingClientRect(),b=document.querySelector('#cells').getBoundingClientRect();return[a.x+8,a.y+8,b.x+40,b.y+80]");print(name,'touch',p)
        t0=time.time()
        try:drag(*p);print(name,'touch returned')
        except Exception as e:print(name,'touch error',str(e)[:90])
        try:print(name,'answer',J("return (document.querySelector('#p,#plate')||{}).textContent"))
        except Exception as e:print(name,'no answer from the tool',str(e)[:90])
        time.sleep(8);beats(t0,name)
    except Exception as e:print(name,'FAILED',str(e)[:120])
