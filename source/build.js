const fs=require('fs'),r=f=>fs.readFileSync(f,'utf8');
const T=JSON.parse(r('table.json'));
const tab='/* One checked solution for rule 10 per cat position. b = bag, p = pouch, then row, column, turns. */\nconst SOLVED={\n'+Object.entries(T).map(([k,v])=>`'${k}':'${v}'`).join(',\n')+'};\n';
fs.writeFileSync('index.html',r('shell.html').replace('/*FONTS*/',()=>r('embed.css')).replace('/*LOGIC*/',()=>r('trips.js')+r('logic.js')+tab+'const SOLS='+r('solved.json')+';\n').replace('/*REST*/',()=>r('hand.js')+r('art.js')+r('art2.js')+r('people.js')+r('agents.js')+r('sound.js')+r('text.js')+r('tales.js')+r('ui.js')));
console.log(fs.statSync('index.html').size);
