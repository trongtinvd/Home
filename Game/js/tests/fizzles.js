/* --- fizzles --- */
test('Summon fails when its Zone type is a creature',async()=>{
  const b=boardSig();await play(SUM('Golem',1,1,AUTO('enemy','creature')));
  eq(boardSig(),b,'board must not change');ok(TEST_LOG.some(l=>/Summon fizzles/.test(l)),'log should say it fizzled');
});
test('Summon fails when its Zone is a player',async()=>{
  const b=boardSig();await play(SUM('X',1,1,PICK('any','player')),[{face:'opp'}]);eq(boardSig(),b,'board must not change');
  await play(SUM('X',1,1,[I('tme')]));eq(boardSig(),b,'Me as Zone: board must not change');
});
test('Summon fails when the chosen side has no empty zone',async()=>{
  for(let r=2;r<4;r++)for(let c=0;c<5;c++)if(!S.board[r][c])S.board[r][c]={name:'Filler',hp:1,max:1,sh:0,atk:0};
  const b=boardSig();await play(SUM());eq(boardSig(),b,'board must not change');
});
test('Summon fails when the Target prompt is skipped',async()=>{
  const b=boardSig();await play(SUM('X',1,1,PICK()),[null]);eq(boardSig(),b,'board must not change');
});
test('Summon with no Zone input is legal but fails',async()=>{
  const gl=[I('summon'),I('string',{text:'X'}),V(1),V(1)];
  eq(cardErrors(gl).join(''),'','legal');ok(analyze(gl)[0].warn.length>0,'warns');
  const b=boardSig();await play(gl);eq(boardSig(),b,'board must not change');
});
test('Magic damage fails when Auto target finds no valid target',async()=>{
  for(let r=0;r<2;r++)for(let c=0;c<5;c++)S.board[r][c]=null;
  const b=boardSig();await play(MD(5,AUTO('enemy','creature')));
  eq(boardSig(),b,'nothing may take damage');ok(TEST_LOG.some(l=>/no valid enemy creature/.test(l)),'log should say no valid target');
});
test('Magic damage fails when Target prompt is skipped',async()=>{
  const b=boardSig();await play(MD(5,PICK()),[null]);eq(boardSig(),b,'nothing may take damage');
});
test('Magic damage with no Target input is legal but fails',async()=>{
  const gl=[I('magicdmg'),V(5)];eq(cardErrors(gl).join(''),'','legal');
  const b=boardSig();await play(gl);eq(boardSig(),b,'nothing may take damage');
});
test('Target rejects an invalid pick and asks again',async()=>{
  const r=await play(MD(7,PICK('enemy','player')),[{cell:[1,0]},{face:'me'},{face:'opp'}]);
  eq(S.hp.opp,93,'opponent takes 7');eq(S.hp.me,100,'you are untouched');eq(S.board[1][0].hp,6,'Goblin untouched');eq(r.leftover,0,'all 3 picks were asked for');
});
test('Auto target only hits the allowed type (my creature)',async()=>{
  await play(MD(3,AUTO('mine','creature')));eq(S.board[2][3].hp,3,'Squire takes 3');eq(S.hp.opp,100,'opponent untouched');
});
test('A fizzled card still goes to the graveyard',async()=>{
  await play(SUM('X',1,1,AUTO('enemy','player')));eq(S.gy.length,1,'1 card in graveyard');
});
test('Summon with an enemy empty-zone type summons on that side',async()=>{
  await play(SUM('Spy',1,1,AUTO('enemy','empty')));eq(unitsOn('enemy').filter(u=>u.name==='Spy').length,1,'Spy on enemy side');
});
test('Negative damage deals nothing',async()=>{
  const b=boardSig();await play(MD(-4));eq(boardSig(),b,'nothing changes');
});
test('Division by zero gives 0',async()=>{
  await play([I('magicdmg'),...OPP,I('math2',{op:'div'}),V(10),V(0)]);eq(S.hp.opp,100,'0 damage');
});
test('Math nests correctly: (2×3)+log2(8) = 9',async()=>{
  await play([I('magicdmg'),...OPP,I('math2',{op:'add'}),I('math2',{op:'mul'}),V(2),V(3),I('math2',{op:'log'}),V(8),V(2)]);eq(S.hp.opp,91,'9 damage');
});
test('An illegal card that reaches play fizzles instead of resolving',async()=>{
  const b=boardSig();await play([I('magicdmg'),...OPP]);eq(boardSig(),b,'nothing changes');eq(S.gy.length,1,'goes to graveyard');
});
