/* ---------- effects ---------- */
function checkOver(){
  if(S.over)return;
  if(S.hp.opp<=0){S.over=true;log('Opponent defeated!','good');$('#stackMsg').textContent='Opponent defeated. Press Reset board to play again.';}
  if(S.hp.me<=0){S.over=true;log('You were defeated.','hit');$('#stackMsg').textContent='You were defeated. Press Reset board.';}
}
function fire(type,origin){
  S.armed=S.armed.filter(a=>{
    if(a.type===type){fireQ.push({a,origin});return false;}
    return true;
  });
}
async function damage(t,amt,ctx){
  amt=Math.floor(amt); // round down, like every effect
  if(amt<=0)return 0;
  let dealt=0;
  if(t.face){
    const w=t.face;S.hp[w]-=amt;dealt=amt; // no shield, and player HP can go below 0
    log((w==='me'?'You take ':'Opponent takes ')+amt+' damage.','hit');
  }else{
    const [r,c]=t.cell;const u=S.board[r][c];if(!u)return 0;
    u.hp-=amt;dealt=amt;flashCell(t.cell); // no shield
    log(u.name+' takes '+amt+' damage.','hit');
    if(u.hp<=0){S.board[r][c]=null;log(u.name+' dies.','hit');fire('ondeath',{cell:t.cell});}
  }
  if(ctx.lifelink){const h=Math.floor(dealt*ctx.lifelink.p.pct/100);if(h>0){S.hp.me=Math.min(S.max.me,S.hp.me+h);log('Lifelink: you heal '+h+'.','good');}}
  fire('onhit',t);
  render();checkOver();
  await sleep(speed/2);
  return dealt;
}
function heal(t,v){
  v=Math.floor(v);if(v<=0)return;
  if(t.face){S.hp[t.face]=Math.min(S.max[t.face],S.hp[t.face]+v);log((t.face==='me'?'You':'Opponent')+' heal '+v+'.','good');}
  else{const u=S.board[t.cell[0]][t.cell[1]];if(!u)return;u.hp=Math.min(u.max,u.hp+v);flashCell(t.cell);log(u.name+' heals '+v+'.','good');}
}
function shield(t,v){
  v=Math.floor(v);if(v<=0)return;
  if(t.face){S.sh[t.face]+=v;log((t.face==='me'?'You':'Opponent')+' gain '+v+' shield.','good');}
  else{const u=S.board[t.cell[0]][t.cell[1]];if(!u)return;u.sh+=v;flashCell(t.cell);log(u.name+' gains '+v+' shield.','good');}
}
function armTrigger(inst,unit,st,ctx){
  const type={onhit:'onhit',ondeath:'ondeath',timer:'timer',ondraw:'ondraw'}[inst.id];
  S.armed.push({type,n:inst.id==='timer'?Math.max(1,Math.round(inst.p.turns)):0,unit:cloneG(unit),st:{...st},src:ctx.name,lifelink:ctx.lifelink,at:S.playNo,origin:null,delayed:false});
  log('Armed '+lbl(inst)+' with payload '+unit.map(lbl).join(' + ')+'.','sys');
  renderArmed();
}
function drawCard(n=1){
  for(let i=0;i<Math.round(n);i++){
    if(!S.deck.length){log('Deck is empty, draw fizzles.','dim');return;}
    if(S.hand.length>=12){log('Hand full, draw fizzles.','dim');return;}
    const t=S.deck.pop();S.hand.push(t);log('You draw '+t.name+'.','good');
    fire('ondraw',null);
  }
  render();
}
async function applyEffect(inst,anchor,st,val,ctx,opts){
  const id=inst.id,p=inst.p;
  const targets=expand(anchor,st);
  const splashHit=async(sv)=>{
    if(!anchor.cell)return;
    const keys=new Set(targets.map(t=>t.cell&&t.cell.join(',')));
    for(const n of neighbors(anchor.cell)){if(!keys.has(n.join(',')))await damage({cell:n},Math.max(0,sv),ctx);}
  };
  switch(id){
    case 'damage':case 'sacrifice':case 'magicdmg':
      if(id==='sacrifice')ctx.destroyed=true;
      for(const t of targets)await damage(t,val,ctx);break;
    case 'fireball':
      for(const t of targets)await damage(t,val,ctx);
      await splashHit(st.nul?0:p.splash+ctx.amp);break;
    case 'mend':targets.forEach(t=>heal(t,val));render();break;
    case 'ward':targets.forEach(t=>shield(t,val));render();break;
    case 'blackhole':
      targets.forEach(t=>{if(t.cell){const u=S.board[t.cell[0]][t.cell[1]];if(u){S.board[t.cell[0]][t.cell[1]]=null;log(u.name+' is exiled.','hit');}}});
      render();break;
    case 'meteor':
      if(!opts.delayed){
        S.armed.push({type:'timer',n:Math.max(1,Math.round(p.delay)),unit:cloneG([inst]),st:{...st},src:ctx.name,lifelink:ctx.lifelink,at:S.playNo,origin:anchor,delayed:true});
        log('A meteor is incoming in '+Math.max(1,Math.round(p.delay))+' play(s).','sys');renderArmed();return;
      }
      for(const t of targets)await damage(t,val,ctx);
      await splashHit(st.nul?0:p.splash+ctx.amp);break;
  }
}
async function execute(inst,st,ctx,opts){
  const id=inst.id,g=G[id],p=inst.p;
  if(g.c==='util'){
    if(id==='draw')drawCard(p.count);
    if(id==='recall'){for(let i=0;i<Math.round(p.count);i++){if(S.gy.length&&S.hand.length<12){const c=S.gy.pop();S.hand.push(c);log(c.name+' returns to your hand.','good');}else{log('Nothing to recall.','dim');break;}}}
    if(id==='rebound'){ctx.rebound=true;log('This card will return to your hand.','good');}
    render();return;
  }
  if(st.fizzle>0&&Math.random()*100<st.fizzle){log(g.n+' fizzled.','dim');return;}
  const reps=Math.max(1,Math.round(st.mult));
  if(id==='summon'){
    const total=reps;
    for(let r=0;r<total;r++){
      // Summon can only go in an empty zone. The Object type is applied strictly:
      // a type that can't be an empty zone (creature / player) means there is nowhere to summon, so it fizzles.
      let f={side:'mine',kind:'empty'};
      if(st.filter){
        if(!['empty','zone','any'].includes(st.filter.kind)){log('Summon fizzles: '+(/^[aeiou]/.test(tlbl(st.filter))?'an ':'a ')+tlbl(st.filter)+' is not an empty zone.','dim');break;}
        f={side:st.filter.side,kind:'empty'};
      }
      const t=await chooseTarget('Summon'+(total>1?' ('+(r+1)+'/'+total+')':''),f,st.random);
      if(!t){log('Summon skipped.','dim');break;}
      const pos=t.cell;
      const A=inst.args||[], here={cell:pos};
      // older saved cards kept name/power/hp on the node itself; use those when there is no input node
      // name may be empty; Power and HP are rounded down (put a Round node in front to round up); no HP minimum
      const nm=String(await evalExpr(A[0],'str',here,p.name!=null?p.name:''));
      const atk=Math.floor(await evalExpr(A[1],'num',here,p.atk!=null?+p.atk:1));
      const hp=Math.floor(await evalExpr(A[2],'num',here,p.hp!=null?+p.hp:1));
      S.board[pos[0]][pos[1]]={name:nm,hp,max:hp,sh:0,atk};log((nm||'(nameless creature)')+' appears ('+atk+' power, '+hp+' HP).','good');flashCell(pos);render();
      // 0 or less HP: it enters, then dies right away (counts as a death, so On Death triggers fire)
      if(hp<=0){await sleep(speed/2);S.board[pos[0]][pos[1]]=null;log((nm||'(nameless creature)')+' dies.','hit');fire('ondeath',{cell:pos});render();}
    }
    render();await sleep(speed/2);return;
  }
  let anchor;
  if(opts.origin)anchor=opts.origin;
  else if(st.self)anchor={face:'me'};
  else{
    const f=st.filter||{side:'any',kind:'any'}; // no Object type: anything can be targeted (it may fizzle)
    anchor=await chooseTarget(g.n,f,st.random);
  }
  if(!anchor){log(g.n+': no target.','dim');return;}
  if(id==='magicdmg'&&anchor.cell&&!S.board[anchor.cell[0]][anchor.cell[1]])log(g.n+' hits an empty zone and fizzles.','dim');
  let base={damage:p.dmg,fireball:p.dmg,sacrifice:p.dmg,mend:p.heal,ward:p.shield,meteor:p.dmg}[id]||0;
  if(id==='magicdmg'){const a=(inst.args||[])[0];if(!a)log('Magic damage has no value input: 0 damage.','dim');base=await evalExpr(a,'num',anchor,0);}
  let val=Math.max(0,base+st.bonus+ctx.amp);
  if(st.nul&&['fireball','sacrifice','meteor'].includes(id))val=0;
  for(let r=0;r<reps;r++)await applyEffect(inst,anchor,st,val,ctx,opts);
  if(st.chain&&anchor.cell&&id!=='meteor'&&id!=='blackhole'){
    for(let b=0;b<Math.round(st.chain.n);b++){
      const adj=neighbors(anchor.cell);const pt=adj[Math.floor(Math.random()*adj.length)];
      log('Chain bounces to another zone.','dim');
      await applyEffect(inst,{cell:pt},{...st,area:null,pierce:false,adj:false,chain:null},Math.floor(val*st.chain.pct/100),ctx,opts);
    }
  }
}
const freshSt=()=>({filter:null,bonus:0,mult:1,pierce:false,chain:null,nul:false,fizzle:0,area:null,adj:false,random:false,self:false});
function applyMod(st,inst){
  const id=inst.id,p=inst.p;
  if(id==='heavy')st.bonus+=p.bonus;
  if(id==='pierce')st.pierce=true;
  if(id==='chain')st.chain={n:p.repeats,pct:p.pct};
  if(id==='echo')st.mult*=Math.max(1,p.times);
  if(id==='fizzle')st.fizzle=p.chance;
}
function applyTarget(st,inst){
  const id=inst.id;
  if((id==='manual'||id==='auto')){const a=(inst.args||[])[0];st.filter=a?{...a.p}:null;}
  if(id==='column'||id==='row')st.area=id;
  if(id==='adjacent')st.adj=true;
  if(id==='random'||id==='auto')st.random=true;
  if(id==='manual')st.random=false;
  if(id==='self')st.self=true;
}
async function drain(){
  while(fireQ.length&&guard<80&&!S.over){
    guard++;const f=fireQ.shift();
    log('Trigger fires: '+f.a.unit.map(lbl).join(' + ')+'.','sys');
    await runGlyphs(f.a.unit,{name:f.a.src,lifelink:f.a.lifelink,amp:0},{st:f.a.st,origin:f.origin||f.a.origin||null,delayed:f.a.delayed});
  }
}
async function runGlyphs(list,ctx,opts={}){
  list=pairValues(list);
  let st=opts.st?{...opts.st}:freshSt();
  const step=async(inst,hold)=>{
    const g=G[inst.id];
    if(g.c==='mod')applyMod(st,inst);
    else if(g.c==='target'){if(inst.id==='objtype')log('Object type with no Target above it does nothing.','dim');else applyTarget(st,inst);}
    else if(g.c==='passive'){
      if(inst.id==='amplifier'){ctx.amp+=inst.p.bonus;log('Amplifier: later glyphs +'+inst.p.bonus+'.','dim');}
      else if(inst.id!=='lifelink')log(g.n+' is a passive with no effect on a spell.','dim');
    }else if(g.c==='value'){
      log(G[inst.id].n+' node with nothing above it to feed does nothing.','dim');
    }else if(g.c==='effect'||g.c==='util'){
      await execute(inst,st,ctx,opts);
      if(!hold)st=freshSt();
      await drain();
    }
  };
  for(let i=0;i<list.length&&!S.over;i++){
    const inst=list[i],g=G[inst.id];
    if(opts.top)hi(inst._i);
    await sleep(speed);
    if(g.c==='multi'){
      const n=Math.max(1,Math.round(inst.p.count));const grp=list.slice(i+1,i+1+n);
      log('Multicast: casting '+grp.map(lbl).join(' + ')+' together.','dim');
      for(let k=0;k<grp.length;k++){if(opts.top)hi(grp[k]._i);await step(grp[k],true);}
      st=freshSt();i+=grp.length;continue;
    }
    if(g.c==='trigger'){
      let j=i+1;const unit=[];
      while(j<list.length){unit.push(list[j]);const cc=G[list[j].id].c;j++;if(cc==='effect'||cc==='util')break;}
      if(unit.length)armTrigger(inst,unit,st,ctx);else log(g.n+' has no payload.','dim');
      st=freshSt();i=j-1;continue;
    }
    await step(inst,false);
  }
}

