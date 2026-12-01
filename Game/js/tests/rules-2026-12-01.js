/* --- rules set 2026-12-01 --- */
const BULL=[I('summon'),...AUTO('mine','empty'),I('string',{text:'Bullhead'}),
  I('math2',{op:'max'}),I('groupstat',{group:'enemy',agg:'max',stat:'power'}),I('groupstat',{group:'enemy',agg:'max',stat:'maxhp'}),
  I('math2',{op:'min'}),I('groupstat',{group:'enemy',agg:'min',stat:'power'}),I('groupstat',{group:'enemy',agg:'min',stat:'maxhp'})];
test('Summon: Bullhead enters as 12/0 and dies at once',async()=>{
  const before=unitsOn('mine').length;await play(BULL);
  ok(TEST_LOG.some(l=>/Bullhead appears \(12 power, 0 HP\)/.test(l)),'enters as 12/0');
  ok(TEST_LOG.some(l=>/Bullhead dies/.test(l)),'then dies');eq(unitsOn('mine').length,before,'not left on the board');
});
test('Summon with negative HP enters and dies',async()=>{
  await play(SUM('Ghost',1,-3));
  ok(TEST_LOG.some(l=>/Ghost appears/.test(l)),'Ghost entered');ok(!unitsOn('mine').some(u=>u.name==='Ghost'),'Ghost gone');
});
test('Magic damage rounds down',async()=>{await play(MD(4.9));eq(S.hp.opp,96,'4.9 → 4');
  await play(MD(0.9));eq(S.hp.opp,96,'0.9 → 0, no damage');});
test('Summon: empty name is allowed',async()=>{await play(SUM('',2,2));ok(unitsOn('mine').some(u=>u.name===''&&u.atk===2),'nameless 2/2 creature');});
test('Summon: Power and HP round down',async()=>{await play(SUM('R',2.9,3.9));ok(unitsOn('mine').some(u=>u.name==='R'&&u.atk===2&&u.hp===3),'2.9/3.9 → 2/3');});
test('Round up in front of Summon inputs',async()=>{
  await play([I('summon'),...AUTO('mine','empty'),I('string',{text:'U'}),I('round'),V(2.1),I('round'),V(3.2)]);
  ok(unitsOn('mine').some(u=>u.name==='U'&&u.atk===3&&u.hp===4),'2.1/3.2 → 3/4');
});
test('Round down / to nearest',async()=>{
  await play([I('magicdmg'),...OPP,I('round',{mode:'down'}),V(4.9)]);eq(S.hp.opp,96,'4.9 down = 4');
  await play([I('magicdmg'),...OPP,I('round',{mode:'near'}),V(2.5)]);eq(S.hp.opp,93,'2.5 nearest = 3');
});
test('Round inside Math is legal; Round with no input is illegal',async()=>{
  eq(cardErrors([I('magicdmg'),...OPP,I('math2'),I('round'),V(1.5),V(2)]).join(''),'','nested Round');
  ok(cardErrors([I('magicdmg'),...OPP,I('round')]).length>0,'Round needs a value');
});
test('Magic damage: no shield, player HP can go below 0',async()=>{
  S.sh.opp=5;S.hp.opp=3;await play(MD(10));eq(S.hp.opp,-7,'3 - 10 = -7, shield ignored');
});
test('Target with no Object type can pick anything, empty zone fizzles',async()=>{
  const b=boardSig();const r=await play(MD(5,PICK()),[{cell:[3,0]}]);eq(r.leftover,0,'empty zone accepted as a target');
  eq(boardSig(),b,'nothing changes');ok(TEST_LOG.some(l=>/hits an empty zone and fizzles/.test(l)),'log says it fizzled');
});
test('Target with no Object type accepts my own player',async()=>{await play(MD(4,PICK()),[{face:'me'}]);eq(S.hp.me,96,'I take 4');});
test('Me and Opponent targets',async()=>{await play(MD(4,[I('tme')]));eq(S.hp.me,96,'Me takes 4');await play(MD(3,[I('topp')]));eq(S.hp.opp,97,'Opponent takes 3');});
test('Auto target with no Object type can land anywhere',async()=>{
  const seen=new Set();for(let k=0;k<300&&seen.size<3;k++){resetBoard();const t=await chooseTarget('x',{side:'any',kind:'any'},true);seen.add(t.face?t.face:(t.cell[0]>=2?'mine':'enemy'));}
  ok(seen.has('me')||seen.has('mine'),'can hit my side');ok(seen.has('enemy')||seen.has('opp'),'can hit enemy side');
});
test('String can never be a number input',async()=>{
  ok(cardErrors([I('magicdmg'),...OPP,I('string',{text:'5'})]).some(e=>/never gives a number/.test(e)),'String "5" as damage is illegal');
  ok(cardErrors([I('summon'),I('auto'),I('string'),I('string',{text:'3'}),V(1)]).length>0,'String as Power is illegal');
});
test('All sample deck cards are legal',async()=>{SAMPLES.forEach(([n,g])=>eq(cardErrors(g).join(' | '),'',n));});

/* --- targets as inputs, Copy target --- */
const EXEC=SAMPLES.find(([n])=>n==='Executioner')[1];
test('Executioner: one pick, damage = that creature\'s HP (Copy target)',async()=>{
  const r=await play(EXEC,[{cell:[1,0]}]);eq(r.leftover,0,'only one pick asked');eq(S.board[1][0],null,'Goblin (6 HP) dies');
});
test('Value: stat of a second Target can read a different creature',async()=>{
  await play([I('magicdmg'),...PICK(),I('value',{mode:'stat',stat:'hp'}),...PICK()],[{face:'opp'},{cell:[1,2]}]);eq(S.hp.opp,88,'opponent takes the Dummy\'s 12 HP');
});
test('Value: stat of with no target gives 0',async()=>{
  await play([I('magicdmg'),...OPP,I('value',{mode:'stat',stat:'hp'})]);eq(S.hp.opp,100,'0 damage');
});
test('Copy target with nothing picked before it gives no target (fails)',async()=>{
  const gl=MD(5,[I('copyt')]);ok(analyze(gl)[1].warn.length>0,'designer warns');
  const b=boardSig();await play(gl);eq(boardSig(),b,'nothing changes');
});
test('Copy target reuses the target of an earlier ability on the card',async()=>{
  await play([...MD(2,PICK()),...MD(3,[I('copyt')])],[{cell:[1,2]}]);eq(S.board[1][2].hp,7,'Dummy takes 2 + 3');
});
test('Copy target copies Me / Opponent too',async()=>{
  await play([...MD(1,[I('tme')]),...MD(2,[I('copyt')])]);eq(S.hp.me,97,'both hit me');
});
test('Copy target does not carry over to the next card',async()=>{
  await play(MD(1,[I('tme')]));const b=boardSig();await play(MD(5,[I('copyt')]));eq(boardSig(),b,'second card copies nothing');
});
test('Doppelganger copies a picked creature into an empty zone',async()=>{
  const D=SAMPLES.find(([n])=>n==='Doppelganger')[1];
  const r=await play(D,[{cell:[3,0]},{cell:[0,4]}]);eq(r.leftover,0,'two picks');
  const u=S.board[3][0];ok(u&&u.name==='Wraith'&&u.atk===5&&u.hp===7,'a 5/7 Wraith copy');
});
test('Summon fails on an occupied zone',async()=>{
  const b=boardSig();await play(SUM('X',1,1,PICK()),[{cell:[2,3]}]);eq(boardSig(),b,'Squire zone: nothing changes');
});
test('Designer warns when Summon\'s Zone can never be empty',async()=>{
  ok(analyze(SUM('X',1,1,[I('topp')]))[0].warn.some(w=>/player/.test(w)),'Opponent as zone');
  ok(analyze(SUM('X',1,1,AUTO('enemy','creature')))[0].warn.some(w=>/never an empty zone/.test(w)),'creature type as zone');
});
