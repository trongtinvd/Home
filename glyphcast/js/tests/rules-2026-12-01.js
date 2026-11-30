/* --- rules set 2026-12-01 --- */
const BULL=[I('auto'),T('mine','empty'),I('summon'),I('string',{text:'Bullhead'}),
  I('math2',{op:'max'}),I('groupstat',{group:'enemy',agg:'max',stat:'power'}),I('groupstat',{group:'enemy',agg:'max',stat:'maxhp'}),
  I('math2',{op:'min'}),I('groupstat',{group:'enemy',agg:'min',stat:'power'}),I('groupstat',{group:'enemy',agg:'min',stat:'maxhp'})];
test('Summon: Bullhead enters as 12/0 and dies at once',async()=>{
  const before=unitsOn('mine').length;await play(BULL);
  ok(TEST_LOG.some(l=>/Bullhead appears \(12 power, 0 HP\)/.test(l)),'enters as 12/0');
  ok(TEST_LOG.some(l=>/Bullhead dies/.test(l)),'then dies');eq(unitsOn('mine').length,before,'not left on the board');
});
test('Summon with negative HP dies and fires On Death',async()=>{
  S.armed=[];await play([I('ondeath'),I('auto'),T('enemy','player'),...MD(2),I('auto'),T('mine','empty'),...SUM('Ghost',1,-3)]);
  ok(!unitsOn('mine').some(u=>u.name==='Ghost'),'Ghost gone');ok(TEST_LOG.some(l=>/Trigger fires/.test(l)),'On Death trigger fired');
});
test('Magic damage rounds down',async()=>{await play([I('auto'),T('enemy','player'),...MD(4.9)]);eq(S.hp.opp,96,'4.9 → 4');
  await play([I('auto'),T('enemy','player'),...MD(0.9)]);eq(S.hp.opp,96,'0.9 → 0, no damage');});
test('Summon: empty name is allowed',async()=>{await play([I('auto'),T('mine','empty'),...SUM('',2,2)]);ok(unitsOn('mine').some(u=>u.name===''&&u.atk===2),'nameless 2/2 creature');});
test('Summon: Power and HP round down',async()=>{await play([I('auto'),T('mine','empty'),...SUM('R',2.9,3.9)]);ok(unitsOn('mine').some(u=>u.name==='R'&&u.atk===2&&u.hp===3),'2.9/3.9 → 2/3');});
test('Round up in front of Summon inputs',async()=>{
  await play([I('auto'),T('mine','empty'),I('summon'),I('string',{text:'U'}),I('round'),V(2.1),I('round'),V(3.2)]);
  ok(unitsOn('mine').some(u=>u.name==='U'&&u.atk===3&&u.hp===4),'2.1/3.2 → 3/4');
});
test('Round down / to nearest',async()=>{
  await play([I('auto'),T('enemy','player'),I('magicdmg'),I('round',{mode:'down'}),V(4.9)]);eq(S.hp.opp,96,'4.9 down = 4');
  await play([I('auto'),T('enemy','player'),I('magicdmg'),I('round',{mode:'near'}),V(2.5)]);eq(S.hp.opp,93,'2.5 nearest = 3');
});
test('Round inside Math is legal; Round with no input is illegal',async()=>{
  eq(cardErrors([I('auto'),I('magicdmg'),I('math2'),I('round'),V(1.5),V(2)]).join(''),'','nested Round');
  ok(cardErrors([I('auto'),I('magicdmg'),I('round')]).length>0,'Round needs a value');
});
test('Magic damage: no shield, player HP can go below 0',async()=>{
  S.sh.opp=5;S.hp.opp=3;await play([I('auto'),T('enemy','player'),...MD(10)]);eq(S.hp.opp,-7,'3 - 10 = -7, shield ignored');
});
test('Magic damage with no Target node can pick anything, empty zone fizzles',async()=>{
  const b=boardSig();const r=await play(MD(5),[{cell:[3,0]}]);eq(r.leftover,0,'empty zone accepted as a target');
  eq(boardSig(),b,'nothing changes');ok(TEST_LOG.some(l=>/hits an empty zone and fizzles/.test(l)),'log says it fizzled');
});
test('Target with no Object type accepts my own player',async()=>{await play([I('manual'),...MD(4)],[{face:'me'}]);eq(S.hp.me,96,'I take 4');});
test('Auto target with no Object type can land anywhere',async()=>{
  const seen=new Set();for(let k=0;k<300&&seen.size<3;k++){resetBoard();const t=await chooseTarget('x',{side:'any',kind:'any'},true);seen.add(t.face?t.face:(t.cell[0]>=2?'mine':'enemy'));}
  ok(seen.has('me')||seen.has('mine'),'can hit my side');ok(seen.has('enemy')||seen.has('opp'),'can hit enemy side');
});
test('String can never be a number input',async()=>{
  ok(cardErrors([I('auto'),I('magicdmg'),I('string',{text:'5'})]).some(e=>/never gives a number/.test(e)),'String "5" as damage is illegal');
  ok(cardErrors([I('auto'),I('summon'),I('string'),I('string',{text:'3'}),V(1)]).length>0,'String as Power is illegal');
});
test('All sample deck cards are legal',async()=>{SAMPLES.forEach(([n,g])=>eq(cardErrors(g).join(' | '),'',n));});

