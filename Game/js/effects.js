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
async function summon(inst,st){
  // Summon can only go in an empty zone. The Object type is applied strictly:
  // a type that can't be an empty zone (creature / player) means there is nowhere to summon, so it fizzles.
  const p=inst.p;
  let f={side:'mine',kind:'empty'};
  if(st.filter){
    if(!['empty','zone','any'].includes(st.filter.kind)){log('Summon fizzles: '+(/^[aeiou]/.test(tlbl(st.filter))?'an ':'a ')+tlbl(st.filter)+' is not an empty zone.','dim');return 0;}
    f={side:st.filter.side,kind:'empty'};
  }
  const t=await chooseTarget('Summon',f,st.random);
  if(!t){log('Summon skipped.','dim');return 0;}
  const pos=t.cell;
  const A=inst.args||[], here={cell:pos};
  // older saved cards kept name/power/hp on the node itself; use those when there is no input node
  // name may be empty; Power and HP are rounded down (put a Round node in front to round up); no HP minimum
  const nm=String(await evalExpr(A[0],'str',here,p.name!=null?p.name:''));
  const atk=Math.floor(await evalExpr(A[1],'num',here,p.atk!=null?+p.atk:1));
  const hp=Math.floor(await evalExpr(A[2],'num',here,p.hp!=null?+p.hp:1));
  S.board[pos[0]][pos[1]]={name:nm,hp,max:hp,sh:0,atk};log((nm||'(nameless creature)')+' appears ('+atk+' power, '+hp+' HP).','good');flashCell(pos);render();
  // 0 or less HP: it enters, then dies right away
  if(hp<=0){await sleep(speed/2);S.board[pos[0]][pos[1]]=null;log((nm||'(nameless creature)')+' dies.','hit');render();}
  await sleep(speed/2);
  return 1; // the creature was summoned (even if it died at once)
}
async function magicDamage(inst,st){
  const g=G[inst.id];
  const f=st.filter||{side:'any',kind:'any'}; // no Object type: anything can be targeted (it may fizzle)
  const anchor=await chooseTarget(g.n,f,st.random);
  if(!anchor){log(g.n+': no target.','dim');return 0;}
  if(anchor.cell&&!S.board[anchor.cell[0]][anchor.cell[1]]){log(g.n+' hits an empty zone and fizzles.','dim');return 0;}
  const a=(inst.args||[])[0];if(!a)log('Magic damage has no value input: 0 damage.','dim');
  const val=Math.max(0,await evalExpr(a,'num',anchor,0));
  await damage(anchor,val);
  return 1; // it got to the damage part: success, even for 0 damage
}
/* One ability slot of Then: its own Target nodes, then the ability. st = target state passed in from above. */
async function runBlock(b,st,top){
  if(!b||!b.eff){log('Then: an ability is missing.','dim');return 0;}
  st={...st};
  b.mods.forEach(m=>applyTarget(st,m));
  if(top)hi(b.eff._i);
  return await execute(b.eff,st);
}
async function thenNode(inst,st,top){
  const [a,b]=inst.args||[];
  const r1=await runBlock(a,st,top);
  if(S.over)return r1;
  if(!r1){log('Then: the first ability failed, so the second is skipped.','dim');return 0;}
  const r2=await runBlock(b,freshSt(),top);
  log('Then: '+(r2?'both abilities succeeded.':'the second ability failed.'),'dim');
  return r2?1:0;
}
/* Every ability returns 1 (success or partial success) or 0 (failed). */
async function execute(inst,st,top){
  let r=0;
  if(inst.id==='summon')r=await summon(inst,st);
  else if(inst.id==='magicdmg')r=await magicDamage(inst,st);
  else if(inst.id==='then')r=await thenNode(inst,st,top);
  return r?1:0;
}
const freshSt=()=>({filter:null,random:false});
function applyTarget(st,inst){
  const a=(inst.args||[])[0];st.filter=a?{...a.p}:null;
  st.random=inst.id==='auto';
}
async function runGlyphs(list,opts={}){
  list=pairValues(list);
  let st=freshSt();
  for(let i=0;i<list.length&&!S.over;i++){
    const inst=list[i],g=G[inst.id];
    if(opts.top)hi(inst._i);
    await sleep(speed);
    if(g.c==='target'){if(inst.id==='objtype')log('Object type with no Target above it does nothing.','dim');else applyTarget(st,inst);}
    else if(g.c==='value')log(g.n+' node with nothing above it to feed does nothing.','dim');
    else if(g.c==='effect'){await execute(inst,st,opts.top);st=freshSt();}
  }
}
