"""Checks that every word Sill shows has a Turkish version. Run from the repo root."""
import re,glob,sys
lit=r'"((?:[^"\\]|\\.)*)"'; keys=set()
for f in glob.glob('Sources/Sill/*.swift'):
    if 'SelfTest' in f: continue
    s='\n'.join(l for l in open(f).read().split('\n') if not l.strip().startswith('//'))
    for m in re.findall(r'\b(?:L|Text|Toggle|Button|Picker|LabeledContent|Label|Menu|TextField|help|label|accessibilityLabel|peekPicker|confirmationDialog)\('+lit,s)+re.findall(r'row\("[^"]*", '+lit,s)+re.findall(r'(?:icon: "[^"]*", label: |TimerPhase\(label: )'+lit,s): keys.add(m)
keys|={'Prism','Blue','Purple','Pink','Green','Orange','Your own','Small','Standard','Large','Extra large','Media','Status','Timer','Clipboard & note','Studio','Pomodoro'}
keys={k for k in keys if re.search('[A-Za-z]',k) and not k.startswith('\\(')}
spec=lambda t: sorted(re.findall(r'%(?:%|@|ld|\.0f)',t))
have=dict(re.findall(lit+r' = '+lit+';',open('Resources/tr.lproj/Localizable.strings').read()))
bad=[k for k in keys if k not in have]; unused=[k for k in have if k not in keys]
wrong=[k for k,v in have.items() if spec(k)!=spec(v)]
print(len(keys),'words; missing:',bad,'unused:',unused,'placeholders differ:',wrong); sys.exit(bool(bad or wrong))
