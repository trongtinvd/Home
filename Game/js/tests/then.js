/* --- Then node --- */
const THEN=I('then');
const OPP=[I('auto'),T('enemy','player')];   // always hits the opponent
const NOPE=[I('auto'),T('enemy','empty')];   // Magic damage on an empty zone: fizzles (fails)
[
  ['Then with two abilities',[THEN,...MD(1),...MD(2)]],
  ['Then with Target nodes in each slot',[THEN,...OPP,...MD(1),I('manual'),T('mine','empty'),...SUM()]],
  ['Then nested: Then Then A B C',[THEN,THEN,...MD(1),...MD(2),...MD(3)]],
  ['Then nested in the second slot',[THEN,...MD(1),THEN,...MD(2),...MD(3)]],
  ['Target in front of Then',[...OPP,THEN,...MD(1),...MD(2)]],
].forEach(([n,gl])=>test('Legal: '+n,async()=>{eq(cardErrors(gl).join(' | '),'','should be legal');}));
[
  ['Then on its own',[THEN]],
  ['Then with one ability',[THEN,...MD(1)]],
  ['Then with a value instead of an ability',[THEN,...MD(1),V(2)]],
  ['Then whose second slot is a Target with no ability',[THEN,...MD(1),I('auto')]],
  ['Then Then with only two abilities',[THEN,THEN,...MD(1),...MD(2)]],
].forEach(([n,gl])=>test('Illegal: '+n,async()=>{ok(!legal(gl),'should be illegal');}));

test('Then: first succeeds, so the second runs',async()=>{
  await play([THEN,...OPP,...MD(3),...OPP,...MD(4)]);eq(S.hp.opp,93,'3 + 4 damage');
});
test('Then: first fails, so the second is skipped',async()=>{
  await play([THEN,...NOPE,...MD(3),...OPP,...MD(4)]);eq(S.hp.opp,100,'second never ran');
  ok(TEST_LOG.some(l=>/first ability failed/.test(l)),'log says it was skipped');
});
test('Then: a skipped Target prompt counts as a fail',async()=>{
  await play([THEN,I('manual'),...MD(3),...OPP,...MD(4)],[null]);eq(S.hp.opp,100,'second never ran');
});
test('Then: 0 damage still counts as a success',async()=>{
  await play([THEN,...OPP,...MD(0),...OPP,...MD(4)]);eq(S.hp.opp,96,'second ran');
});
test('Then: negative damage still counts as a success',async()=>{
  await play([THEN,...OPP,...MD(-5),...OPP,...MD(4)]);eq(S.hp.opp,96,'second ran');
});
test('Then: a summon that dies at once still counts as a success',async()=>{
  await play([THEN,I('auto'),T('mine','empty'),...SUM('Ghost',1,0),...OPP,...MD(4)]);eq(S.hp.opp,96,'second ran');
});
test('Then Then A B C: all succeed, all run in order',async()=>{
  await play([THEN,THEN,...OPP,...MD(1),...OPP,...MD(2),...OPP,...MD(3)]);eq(S.hp.opp,94,'1 + 2 + 3');
});
test('Then Then A B C: B fails, so the inner Then fails and C is skipped',async()=>{
  await play([THEN,THEN,...OPP,...MD(1),...NOPE,...MD(2),...OPP,...MD(3)]);eq(S.hp.opp,99,'only A hit');
});
test('Then Then A B C: A fails, so B and C are skipped',async()=>{
  await play([THEN,THEN,...NOPE,...MD(1),...OPP,...MD(2),...OPP,...MD(3)]);eq(S.hp.opp,100,'nothing hit');
});
test('Then: a Target in front of Then goes to the first ability only',async()=>{
  await play([...OPP,THEN,...MD(2),...MD(5)],[{face:'me'}]);
  eq(S.hp.opp,98,'first: auto target on the opponent');eq(S.hp.me,95,'second: no Target, so it asked (picked me)');
});
test('Then: abilities after a Then on the card still run',async()=>{
  await play([THEN,...NOPE,...MD(1),...OPP,...MD(2),...OPP,...MD(3)]);eq(S.hp.opp,97,'the Then failed, the next ability ran');
});
