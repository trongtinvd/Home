/* --- illegal combinations (must be rejected) --- */
const ILLEGAL=[
  ['empty card',[]],
  ['Magic damage without a value',[I('magicdmg'),...OPP]],
  ['Summon missing HP',[I('summon'),...AUTO('mine','empty'),I('string'),V(1)]],
  ['Summon with no inputs',[I('summon')]],
  ['Math with one input',[I('magicdmg'),...OPP,I('math2'),V(1)]],
  ['Value on its own',[V(3)]],
  ['String on its own',[I('string')]],
  ['Math on its own',[I('math2'),V(1),V(2)]],
  ['Object type on its own',[T('enemy','creature')]],
  ['Target on its own',[I('manual')]],
  ['Copy target on its own',[...MD(1),I('copyt')]],
  ['Object type under an ability, not a target',[I('magicdmg'),T('enemy','creature'),V(2)]],
  ['Object type in a value slot',[I('magicdmg'),...OPP,T('enemy','creature'),V(2)]],
  ['Target in front of the ability (old style)',[I('manual'),...MD(2,[])]],
  ['Value before the target',[I('magicdmg'),V(2),...OPP]],
  ['Value "stat of" with a value instead of a target',[I('magicdmg'),...OPP,I('value',{mode:'stat'}),V(2)]],
  ['Extra value after a complete Magic damage',[...MD(2),V(9)]],
];
ILLEGAL.forEach(([n,gl])=>test('Illegal: '+n,async()=>{ok(!legal(gl),'should be illegal');}));
test('Illegal cards cannot be added to hand or deck',async()=>{
  const keep=design;design=[I('magicdmg'),...OPP];renderDesign();
  const h=S.hand.length,d=S.deck.length;
  ok($('#addHand').disabled&&$('#addDeck').disabled,'buttons disabled');
  $('#addHand').click();addToDeck('Bad',design);
  eq(S.hand.length,h,'hand unchanged');eq(S.deck.length,d,'deck unchanged');
  design=keep;renderDesign();
});

/* --- legal combinations (must be accepted) --- */
const LEGAL=[
  ['Magic damage + Opponent + value',MD(3)],
  ['Magic damage + Target + type + value',MD(2,PICK('enemy','creature'))],
  ['Magic damage with Me / Copy target',[...MD(1,[I('tme')]),...MD(1,[I('copyt')])]],
  ['Summon with String / Value / Math inputs',[I('summon'),I('auto'),I('string'),I('math2'),V(1),V(2),V(3)]],
  ['Value used as a name',[I('summon'),...AUTO('mine','empty'),V(5),V(1),V(1)]],
  ['Two abilities on one card',[...MD(1,[I('auto')]),...SUM('X',1,1,PICK())]],
  ['Value: stat of a target',[I('magicdmg'),...OPP,I('value',{mode:'stat',stat:'hp'}),I('tme')]],
  ['Value: stat of with no target',[I('magicdmg'),...OPP,I('value',{mode:'stat',stat:'hp'})]],
];
LEGAL.forEach(([n,gl])=>test('Legal: '+n,async()=>{eq(cardErrors(gl).join(' | '),'','should be legal');}));
test('Old value sources are reported as illegal',async()=>{
  ok(cardErrors([I('magicdmg'),...OPP,I('value',{mode:'target',stat:'hp'})]).some(e=>/no longer exists/.test(e)),'old "target" source');
});
