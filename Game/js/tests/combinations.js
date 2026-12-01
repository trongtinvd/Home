/* --- illegal combinations (must be rejected) --- */
const ILLEGAL=[
  ['empty card',[]],
  ['Magic damage without a value',[I('auto'),I('magicdmg')]],
  ['Summon missing HP',[I('auto'),I('summon'),I('string'),V(1)]],
  ['Summon with no inputs',[I('summon')]],
  ['Math with one input',[I('auto'),I('magicdmg'),I('math2'),V(1)]],
  ['Value on its own',[V(3)]],
  ['String on its own',[I('string')]],
  ['Math on its own',[I('math2'),V(1),V(2)]],
  ['Object type on its own',[T('enemy','creature')]],
  ['Object type under an ability, not a target',[I('auto'),I('magicdmg'),T('enemy','creature')]],
  ['Object type in a value slot',[I('auto'),I('magicdmg'),T('enemy','creature'),V(2)]],
  ['Value directly under Target',[I('manual'),V(2),...MD(2)]],
  ['Target with nothing after it',[...SUM(),I('manual')]],
  ['Only modifiers, no ability',[I('auto'),T('enemy','creature')]],
  ['Extra value after a complete Magic damage',[I('auto'),...MD(2),V(9)]],
];
ILLEGAL.forEach(([n,gl])=>test('Illegal: '+n,async()=>{ok(!legal(gl),'should be illegal');}));
test('Illegal cards cannot be added to hand or deck',async()=>{
  const keep=design;design=[I('auto'),I('magicdmg')];renderDesign();
  const h=S.hand.length,d=S.deck.length;
  ok($('#addHand').disabled&&$('#addDeck').disabled,'buttons disabled');
  $('#addHand').click();addToDeck('Bad',design);
  eq(S.hand.length,h,'hand unchanged');eq(S.deck.length,d,'deck unchanged');
  design=keep;renderDesign();
});

/* --- legal combinations (must be accepted) --- */
const LEGAL=[
  ['Magic damage + value',MD(3)],
  ['Target + type + Magic damage',[I('manual'),T('enemy','creature'),...MD(2)]],
  ['Summon with String / Value / Math inputs',[I('auto'),I('summon'),I('string'),I('math2'),V(1),V(2),V(3)]],
  ['Value used as a name',[I('summon'),V(5),V(1),V(1)]],
  ['Two abilities on one card',[I('auto'),...MD(1),I('manual'),...SUM()]],
];
LEGAL.forEach(([n,gl])=>test('Legal: '+n,async()=>{eq(cardErrors(gl).join(' | '),'','should be legal');}));
