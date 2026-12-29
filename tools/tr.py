"""Turkish copies of the pages: reads the finished English pages, writes them to tr/."""
import re,os,base64,glob
W='/home/claude/web/'
T=dict(l.rstrip('\n').split('|||') for l in open(W+'tr.txt') if '|||' in l)
JS=[("`Support with ${show(n)}`","`Destek ol: ${show(n)}`"),("`Support with ${s}`","`Destek ol: ${s}`"),("'Support Ada Yasar'","'Ada Yaşar’a destek ol'"),("`Get Sill for ${show(n)}`","`Sill’i al: ${show(n)}`"),("'Get Sill free'","'Sill’i ücretsiz al'"),("`Get Kiln for ${s}`","`Kiln’i al: ${s}`"),("'Get Kiln free'","'Kiln’i ücretsiz al'"),
("'Loading the sound…'","'Ses yükleniyor…'"),("'The sound didn’t load. Check your connection and try again.'","'Ses yüklenemedi. Bağlantını kontrol edip yeniden dene.'"),("'The loop with nothing on it.'","'Üzerinde hiçbir şey olmayan döngü.'"),("'After Clean up on the master. It’s meant to be louder: that’s part of what it fixed.'","'Master’da Clean up sonrası. Daha yüksek olması normal: düzelttiği şeylerden biri bu.'"),("'Set to the same loudness as the original, so you compare the sound and not the volume.'","'Orijinaliyle aynı yüksekliğe ayarlı; böylece ses düzeyini değil, sesi karşılaştırırsın.'"),("'Press play, then click around the ring.'","'Çal’a bas, sonra halkada gezin.'"),("'Pause' : 'Play the example'","'Duraklat' : 'Örneği çal'"),("`Kiln’s ${b.textContent} page`","`Kiln’in ${b.textContent} sayfası`"),("'Original']","'Orijinal']"),
('Makes the hit and the tail of a sound louder or softer.','Sesin vuruşunu ve kuyruğunu yükseltir ya da yumuşatır.'),('more or less punch','daha çok ya da az vuruş'),('longer or shorter tails','daha uzun ya da kısa kuyruk'),('1 to 50 ms, peak or RMS','1–50 ms, peak veya RMS'),('More punch','Daha çok vuruş'),
('Adds harmonics, from soft tape to wavefolding.','Yumuşak banttan wavefolding’e kadar harmonik ekler.'),('tape, tube, hard clip and fold','tape, tube, hard clip ve fold'),("'Curves'","'Eğriler'"),("'Shape'","'Şekil'"),('drive, bias, tone and mix','drive, bias, tone ve mix'),('evens out the added level','eklenen seviyeyi dengeler'),
('Cuts, tilts and resonates the sound.','Sesi keser, eğer ve rezonans katar.'),('low and high, 12 or 24 dB','alt ve üst, 12 veya 24 dB'),('darker or brighter in one move','tek hareketle daha koyu ya da parlak'),('low, band, high-pass or notch','low, band, high-pass veya notch'),('Sweep on the beat','Ritimle süpürme'),
('Evens out the level and quietens the gaps.','Seviyeyi dengeler ve boşlukları susturur.'),('with knee, makeup and mix','knee, makeup ve mix ile'),('low cut, so bass doesn’t trigger it','low cut, bas tetiklemesin diye'),('threshold, range, hold and release','threshold, range, hold ve release'),('Compressed','Sıkıştırılmış'),
('Sets the width and keeps the bass in the middle.','Genişliği ayarlar ve bası ortada tutar.'),('0 to 200 %','%0–200'),('centres the low end','alt frekansları ortalar'),('up to 30 ms, for extra width','ek genişlik için 30 ms’ye kadar'),("'Wider'","'Daha geniş'")]
SAME=set('V Sill Kiln kiln Windows Mac Transient Saturate Filter Dynamics Stereo LFO Master Notes.pdf Payhip English EN'.split())|{'Clean up','4:12 PM','4:12','Slow Morning','Juno Hale','$','TR'}
import json
VERSION=json.load(open('/home/claude/trigraph-site/site/latest.json'))['version']   # the only place Sill's version is written
VSCRIPT='<script id="v">fetch("https://getsill.pages.dev/latest.json",{cache:"no-cache"}).then(r=>r.json()).then(j=>{if(/^\\d+(\\.\\d+)*$/.test(j.version))document.querySelectorAll("[data-sillv]").forEach(e=>e.textContent=j.version)}).catch(()=>{})</script>'
def number(x): return re.sub(r'(<span data-sillv>)[^<]*',lambda m:m[1]+VERSION,x)
FONT=open(W+'trfont/face.css').read()
def build(site,pages,origin):
    left=set()
    os.makedirs(site+'tr',exist_ok=True)
    for p in pages:
        h=open(site+p).read(); name=p[:-5]; path='/' if name=='index' else '/'+name; tpath='/tr/' if name=='index' else '/tr/'+name
        # the English page: tell browsers and people about the Turkish one
        h=re.sub(r'<link rel="alternate" hreflang.*?><!--l-->','',h); h=re.sub(r'<a class="lang".*?</a><!--l-->','',h); h=re.sub(r'<style id="lang">.*?</style>','',h)
        h=re.sub(r'<script id="v">.*?</script>','',h); h=re.sub(r'(<span data-sillv>)[^<]*',r'\1V',h)
        if "data-sillv" in h: h=h.replace('</body>',VSCRIPT+'</body>',1)
        alt=f'<link rel="alternate" hreflang="en" href="{origin}{path}"><!--l--><link rel="alternate" hreflang="tr" href="{origin}{tpath}"><!--l-->'
        inbar='<div class="bar">' in h; kiln='<div class="w top">' in h
        def link(href,lang,label,short): return f'<a class="lang" href="{href}" lang="{lang}" hreflang="{lang}"'+(f' aria-label="{label}">{short}' if inbar else f'>{label}')+'</a><!--l-->'
        css='' if inbar or kiln else '<style id="lang">.lang{position:absolute;z-index:5;top:14px;right:18px;padding:9px 14px;border-radius:10px;font:500 16px/1.4 Inter,system-ui,sans-serif;color:inherit;text-decoration:none}.lang:hover{text-decoration:underline;text-underline-offset:4px}'+('.lang{right:auto;left:18px;border:1px solid #b9b7c3}@media(max-width:680px){.lang{top:10px;left:12px}}' if 'class="q" href' in h else '@media(max-width:480px){.lang{right:4px;top:8px;padding:10px 8px;font-size:14px}}')+'</style>'
        def put(x,l):
            x=x.replace('</head>',alt+css+'</head>',1)
            if inbar: return x.replace('</nav></div>',l+'</nav></div>',1)
            if kiln: return x.replace('</nav></div>',l+'</nav></div>',1)
            return re.sub(r'(<body[^>]*>)',lambda m:m[1]+l,x,count=1)
        en=put(h,link(tpath,'tr','Türkçe','TR')); open(site+p,'w').write(number(en))
        # the Turkish page
        parts=re.split(r'(<style\b.*?</style>|<script\b.*?</script>)',h,flags=re.S)
        for i,x in enumerate(parts):
            if x.startswith('<style'): parts[i]=re.sub(r'url\((?![/\'"d])',r'url(/',x); continue
            if x.startswith('<script'):
                for a,b in JS: x=x.replace(a,b)
                parts[i]=x; continue
            # phrases, longest first, so whole sentences win over the words inside them
            for a in sorted(T,key=len,reverse=True):
                if a in x:
                    x=re.sub(r'(>\s*)'+re.escape(a)+r'(?=\s*<)',lambda m:m[1]+T[a],x)
                    x=re.sub(r'((?:alt|aria-label|placeholder|title|content)=")'+re.escape(a)+'"',lambda m:m[1]+T[a]+'"',x)
            x=re.sub(r'<span>s</span><span>a</span><span>r</span></i>','<span>ş</span><span>a</span><span>r</span></i>',x)
            x=re.sub(r'(href|src|poster)="(?!https?:|/|#|mailto:|data:)([^"]+)"',r'\1="/\2"',x).replace('data-base=""','data-base="/"')
            x=re.sub(r'href="/(help|privacy|sill|kiln)?(#[^"]*)?"',lambda m:f'href="/tr/{m[1] or ""}{m[2] or ""}"',x)
            x=re.sub(r'(href|content)="https://(getsill|kilnbyada|adayasar)\.pages\.dev/?"',r'\1="https://\2.pages.dev/tr/"',x)
            x=x.replace(origin+'/tr/share.jpg',origin+'/share.jpg')
            left|={t.strip() for t in re.findall(r'>([^<]+)<',x)+re.findall(r'(?:alt|aria-label|placeholder)="([^"]+)"',x) if re.search('[A-Za-z]{2}',t)}-set(T.values())-SAME
            parts[i]=x
        t=''.join(parts).replace('<html lang="en">','<html lang="tr">').replace("location.replace('/'+","location.replace('/tr/'+")
        t=t.replace('</head>',f'<style>{FONT}</style></head>',1)
        open(site+('tr/index.html' if name=='index' else f'tr/{name}.html'),'w').write(number(put(t,link(path,'en','English','EN'))))
    return {x for x in left if not any(x in v for v in T.values())}
