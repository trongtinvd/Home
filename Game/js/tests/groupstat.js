/* --- Group stat / Backstab --- */
const BACKSTAB=[I('auto'),T('enemy','player'),I('magicdmg'),I('groupstat',{group:'enemy',agg:'max',stat:'power'})];
test('Backstab hits the opponent for the greatest enemy power',async()=>{
  resetBoard();await play(BACKSTAB);eq(S.hp.opp,95,'Wraith has 5 power: 5 damage');
});
test('Backstab ignores my own creatures',async()=>{
  resetBoard();S.board[3][0]={name:'Giant',atk:20,hp:5,max:5,sh:0};await play(BACKSTAB);eq(S.hp.opp,95,'still 5 damage');
});
test('Backstab with no enemy creatures deals 0',async()=>{
  resetBoard();for(let r=0;r<2;r++)S.board[r]=[null,null,null,null,null];await play(BACKSTAB);eq(S.hp.opp,100,'0 damage');
});
test('Group stat: total, count, lowest, average',async()=>{
  resetBoard();
  eq(evalGroup({group:'enemy',agg:'sum',stat:'power'}),16,'total enemy power');
  eq(evalGroup({group:'enemy',agg:'count',stat:'power'}),6,'enemy count');
  eq(evalGroup({group:'mine',agg:'min',stat:'hp'}),6,'lowest my HP');
  eq(evalGroup({group:'all',agg:'avg',stat:'power'}),18/7,'average power of all');
});
test('Group stat works inside Math',async()=>{
  resetBoard();await play([I('auto'),T('enemy','player'),I('magicdmg'),I('math2',{op:'mul'}),I('groupstat',{group:'enemy',agg:'max',stat:'power'}),V(2)]);eq(S.hp.opp,90,'5 x 2');
});
test('Legal: Backstab',async()=>{eq(cardErrors(BACKSTAB).join(' | '),'','should be legal');});
test('Illegal: Group stat on its own',async()=>{ok(cardErrors([I('groupstat')]).length>0,'loose Group stat must be illegal');});
test('Export lists every node and round-trips the JSON',async()=>{
  const c={name:'Backstab',glyphs:SAMPLES.find(([n])=>n==='Backstab')[1]};
  const t=exportText([c]);
  ok(/Card: Backstab/.test(t),'has the name');
  ok(/Group stat \(Group: Enemy creatures, Combine: Greatest, Stat: Power\)/.test(t),'has Group stat params');
  ok(/Allowed ← Object type \(Side: Enemy, Kind: Player\)/.test(t),'shows the Object type as an input');
  const j=JSON.parse(t.match(/JSON: (.*)/)[1]);eq(j.glyphs.length,4,'4 nodes in JSON');eq(cardErrors(j.glyphs).join(''),'','JSON card is legal');
});
