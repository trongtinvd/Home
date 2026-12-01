/* ---------- effects ---------- */
function checkOver(){
  if(S.over)return;
  if(S.hp.opp<=0){S.over=true;log('Opponent defeated!','good');$('#stackMsg').textContent='Opponent defeated. Press Reset board to play again.';}
  if(S.hp.me<=0){S.over=true;log('You were defeated.','hit');$('#stackMsg').textContent='You were defeated. Press Reset board.';}
}
async function damage(t,amt){
  amt=Math.floor(amt); // round down, like every effect
  if(amt<=0)return 0;
  if(t.face){
    const w=t.face;S.hp[w]-=amt; // no shield, and player HP can go below 0
    log((w==='me'?'You take ':'Opponent takes ')+amt+' damage.','hit');
  }else{
    const [r,c]=t.cell;const u=S.board[r][c];if(!u)return 0;
    u.hp-=amt;flashCell(t.cell); // no shield
    log(u.name+' takes '+amt+' damage.','hit');
    if(u.hp<=0){S.board[r][c]=null;log(u.name+' dies.','hit');}
  }
  render();checkOver();
  await sleep(speed/2);
  return amt;
}
/* Summon(Zone, Name, Power, HP) */
async function summon(inst){
  const [tz,an,ap,ah]=inst.args||[];
  if(!tz){log('Summon has no Zone input: it fails.','dim');return 0;}
  const t=await evalTgt(tz,'Summon');
  if(!t){log('Summon: no target, it fails.','dim');return 0;}
  if(t.face){log('Summon fizzles: '+tname(t)+' is a player, not an empty zone.','dim');return 0;}
  const pos=t.cell;
  if(S.board[pos[0]][pos[1]]){log('Summon fizzles: '+tname(t)+' is in that zone.','dim');return 0;}
  // name may be empty; Power and HP are rounded down (put a Round node in front to round up); no HP minimum
  const nm=String(await evalExpr(an,'str',''));
  const atk=Math.floor(await evalExpr(ap,'num',1));
  const hp=Math.floor(await evalExpr(ah,'num',1));
  if(S.board[pos[0]][pos[1]]){log('Summon fizzles: the zone was filled meanwhile.','dim');return 0;}
  S.board[pos[0]][pos[1]]={name:nm,hp,max:hp,sh:0,atk};log((nm||'(nameless creature)')+' appears ('+atk+' power, '+hp+' HP).','good');flashCell(pos);render();
  // 0 or less HP: it enters, then dies right away
  if(hp<=0){await sleep(speed/2);S.board[pos[0]][pos[1]]=null;log((nm||'(nameless creature)')+' dies.','hit');render();}
  await sleep(speed/2);
  return 1; // the creature was summoned (even if it died at once)
}
/* Magic damage(Target, Damage) */
async function magicDamage(inst){
  const [ta,va]=inst.args||[];
  if(!ta){log('Magic damage has no Target input: it fails.','dim');return 0;}
  const t=await evalTgt(ta,'Magic damage');
  if(!t){log('Magic damage: no target, it fails.','dim');return 0;}
  if(t.cell&&!S.board[t.cell[0]][t.cell[1]]){log('Magic damage hits an empty zone and fizzles.','dim');return 0;}
  if(!va)log('Magic damage has no Damage input: 0 damage.','dim');
  const val=Math.max(0,await evalExpr(va,'num',0));
  await damage(t,val);
  return 1; // it got to the damage part: success, even for 0 damage
}
/* Then(A, B) */
async function thenNode(inst,top){
  const [a,b]=inst.args||[];
  const run=async e=>{if(!e){log('Then: an ability is missing.','dim');return 0;}if(top)hi(e._i);return await execute(e,top);};
  const r1=await run(a);
  if(S.over)return r1;
  if(!r1){log('Then: the first ability failed, so the second is skipped.','dim');return 0;}
  const r2=await run(b);
  log('Then: '+(r2?'both abilities succeeded.':'the second ability failed.'),'dim');
  return r2?1:0;
}
/* Every ability returns 1 (success or partial success) or 0 (failed). */
async function execute(inst,top){
  let r=0;
  if(inst.id==='summon')r=await summon(inst);
  else if(inst.id==='magicdmg')r=await magicDamage(inst);
  else if(inst.id==='then')r=await thenNode(inst,top);
  return r?1:0;
}
async function runGlyphs(list,opts={}){
  list=parseCard(list);
  CTX={last:null};
  for(let i=0;i<list.length&&!S.over;i++){
    const inst=list[i],g=G[inst.id];
    if(opts.top)hi(inst._i);
    await sleep(speed);
    if(g.c==='effect')await execute(inst,opts.top);
    else log(g.n+' node is not an input of any ability: it does nothing.','dim');
  }
}
