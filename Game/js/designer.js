/* ---------- designer ---------- */
function renderDesign(){
  const C=$('#chain');C.innerHTML='';C.classList.toggle('empty',!design.length);
  const an=analyze(design);
  design.forEach((g,i)=>{
    const w=el('div','ci');w.style.setProperty('--cc','var(--'+G[g.id].c+')');
    const sideOf=e=>{const r=w.getBoundingClientRect();return e.clientY>r.top+r.height/2?'after':'before';};
    const clear=()=>w.classList.remove('before','after');
    w.addEventListener('dragover',e=>{e.preventDefault();e.stopPropagation();clear();w.classList.add(sideOf(e));});
    w.addEventListener('dragleave',clear);
    w.addEventListener('drop',e=>{e.preventDefault();e.stopPropagation();const s=sideOf(e);clear();dropChain(e,s==='after'?i+1:i);});
    const info=an[i];
    const head=el('div','head');
    const drag=el('div','drag');drag.draggable=true;drag.title=G[g.id].d+' (drag to reorder)';
    drag.addEventListener('dragstart',e=>{e.dataTransfer.setData('text/chainidx',String(i));e.dataTransfer.effectAllowed='move';});
    drag.appendChild(el('span','grip','⠿'));
    drag.appendChild(el('span','nm',G[g.id].n));
    if(info.role)drag.appendChild(el('span','role',info.role.replace(/^→ /,'')));
    head.appendChild(drag);
    const params=el('div','params');head.appendChild(params);
    const x=el('button','del','✕');x.title='Remove';x.onclick=()=>{design.splice(i,1);renderDesign();};head.appendChild(x);
    w.appendChild(head);
    (P[g.id]||[]).forEach(([k,label,,type,opts,show])=>{
      if(show&&!show(g.p))return;
      const lab=el('label','',type==='select'?'':label);lab.title=label;
      let inp;
      if(type==='select'){
        inp=el('select');opts.forEach(([v,t])=>{const o=el('option','',t);o.value=v;inp.appendChild(o);});
        inp.value=g.p[k];inp.onchange=()=>{g.p[k]=inp.value;renderDesign();};
      }else if(type==='text'){
        inp=el('input');inp.type='text';inp.value=g.p[k];inp.style.width='110px';inp.oninput=()=>{g.p[k]=inp.value;};
      }else{
        inp=el('input');inp.type='number';inp.value=g.p[k];inp.step='1';inp.oninput=()=>{const v=parseFloat(inp.value);g.p[k]=isNaN(v)?0:v;};
      }
      lab.appendChild(inp);params.appendChild(lab);
    });
    info.err.forEach(t=>w.appendChild(el('div','err','✖ '+t)));
    info.warn.forEach(t=>w.appendChild(el('div','warn','⚠ '+t)));
    if(info.err.length)w.classList.add('bad');
    if(info.depth){w.style.marginLeft=(info.depth*22)+'px';w.classList.add('child');}
    C.appendChild(w);
  });
  if(!design.length)C.appendChild(el('span','','Drop nodes here, or click one below.'));
  const errs=design.length?cardErrors(design):[];
  $('#designErr').textContent=errs.length?'✖ This card is illegal ('+errs.length+' problem'+(errs.length>1?'s':'')+'). Fix the red notes above to add it to your hand or deck.':'';
  $('#addHand').disabled=$('#addDeck').disabled=!design.length||errs.length>0;
}
/* Works out which nodes feed which ability, for indentation and warnings in the designer. */
/* Static check of a card. Each node gets: depth, role, warn[] (allowed but suspicious), err[] (illegal: card can't be built or played). */
function analyze(list){
  const out=list.map(()=>({depth:0,role:'',warn:[],err:[]}));
  const summonWarn=(k,t)=>{if(list[k].id==='summon'&&t&&!['empty','zone','any'].includes(t.kind))
    out[k].warn.push('Its target type ('+tlbl(t)+') is never an empty zone, so this Summon will always fizzle.');};
  /* inputs of an ability node k; a Then passes the target type above it on to its first ability */
  const takeArgs=(k,depth,inherit)=>{let j=k+1;
    ARGS[list[k].id].forEach(([w,l],n)=>{j=w==='eff'?takeEff(j,depth,l,k,n===0?inherit:null):take(j,depth,w,l,k);});return j;};
  /* an ability slot of Then: optional Target nodes, then one ability */
  const takeEff=(i,depth,label,owner,inherit)=>{
    let j=i,t=inherit;
    while(j<list.length&&TGT.has(list[j].id)){
      const k=j;out[k].depth=depth;out[k].role='→ '+label;j=takeArgs(k,depth+1);t=j>k+1?list[k+1].p:null;}
    if(j<list.length&&G[list[j].id]&&G[list[j].id].c==='effect'){
      const k=j;out[k].depth=depth;out[k].role='→ '+label;summonWarn(k,t);return takeArgs(k,depth+1,t);}
    out[owner].err.push('Missing ability "'+label+'": add Summon, Magic damage or Then right below'+(j>i?' the Target node.':' (Target nodes may go in front of it).'));
    return j;
  };
  const take=(i,depth,want,label,owner)=>{
    if(want==='eff')return takeEff(i,depth,label,owner,null);
    if(i>=list.length||!fits(want,list[i].id)){
      if(want!=='type')out[owner].err.push('Missing input "'+label+'": add a '+(want==='str'?'String':'Value or Math')+' node right below.');
      return i;}
    out[i].depth=depth;out[i].role='→ '+label;
    const g=list[i];
    if(want==='num'&&g.id==='string')out[i].err.push('A String is text and never gives a number. Use a Value, Math, Group stat or Round node here.');
    let j=i+1;
    if(ARGS[g.id])ARGS[g.id].forEach(([w,l])=>{j=take(j,depth+1,w,l,i);});
    return j;
  };
  const top=[];let pendingType=null;
  let i=0;
  while(i<list.length){
    const g=list[i];
    if(ARGS[g.id]&&!EXPR.has(g.id)){
      top.push(i);
      const j=takeArgs(i,1,pendingType);
      if(g.id==='manual'||g.id==='auto'){if(j===i+1)out[i].role='';pendingType=j>i+1?list[i+1].p:null;}
      summonWarn(i,pendingType);
      if(G[g.id].c==='effect')pendingType=null;
      i=j;continue;}
    if(EXPR.has(g.id)){
      out[i].err.push(g.id==='objtype'?'Object type must sit right below a Target or Auto target node.':'Not an input of any ability above it. Move it right below the ability (or Math) that should use it.');
      let j=i+1;if(ARGS[g.id]&&g.id!=='objtype')ARGS[g.id].forEach(([w,l])=>{j=take(j,1,w,l,i);});i=j;continue;
    }
    top.push(i);
    if(G[g.id].c==='effect')pendingType=null;
    i++;
  }
  // a modifier / target with no ability after it modifies nothing
  top.forEach((k,n)=>{
    const c=G[list[k].id].c;
    if(c==='target'){
      if(!top.slice(n+1).some(m=>G[list[m].id].c==='effect'))
        out[k].err.push('Nothing to modify: put an ability (like Summon or Magic damage) after it.');
    }
  });
  return out;
}
/* All blocking problems of a card, as text. Empty array = legal. */
function cardErrors(list){
  if(!list||!list.length)return ['The card has no nodes.'];
  if(!list.every(g=>G[g.id]))return ['The card uses a node that no longer exists.'];
  const an=analyze(list),e=[];
  an.forEach((a,i)=>a.err.forEach(t=>e.push(G[list[i].id].n+' (#'+(i+1)+'): '+t)));
  if(!list.some(g=>G[g.id].c==='effect'))e.push('The card has no ability (Summon, Magic damage, Then...).');
  return e;
}
function dropChain(e,idx){
  const g=e.dataTransfer.getData('text/glyph'), ci=e.dataTransfer.getData('text/chainidx');
  const at=idx==null?design.length:idx;
  if(g){design.splice(at,0,I(g));}
  else if(ci!==''){const from=+ci;const [v]=design.splice(from,1);design.splice(from<at?at-1:at,0,v);}
  renderDesign();
}
(function buildPalette(){
  const Pl=$('#palette');
  CATS.forEach(([k,label])=>{
    const list=Object.values(G).filter(g=>g.c===k);
    if(!list.length)return;
    const h=el('div','cat',label.replace(/\s*\(.*\)$/,''));h.style.color='var(--'+k+')';Pl.appendChild(h);
    const grid=el('div','grid');Pl.appendChild(grid);
    list.forEach(g=>{
      const r=el('div','g');r.style.setProperty('--cc','var(--'+k+')');r.draggable=true;r.title=g.d;
      r.addEventListener('dragstart',e=>{e.dataTransfer.setData('text/glyph',g.id);e.dataTransfer.effectAllowed='copy';});
      r.onclick=()=>{design.push(I(g.id));renderDesign();};
      r.appendChild(el('span','gn',g.n));
      r.appendChild(el('span','gd',g.d));
      grid.appendChild(r);
    });
  });
})();
const chainEl=$('#chain');
chainEl.addEventListener('dragover',e=>{e.preventDefault();chainEl.classList.add('over');});
chainEl.addEventListener('dragleave',()=>chainEl.classList.remove('over'));
chainEl.addEventListener('drop',e=>{e.preventDefault();chainEl.classList.remove('over');dropChain(e,null);});
$('#clearChain').onclick=()=>{design=[];$('#cardName').value='';renderDesign();};
$('#addHand').onclick=()=>{
  if(!design.length){log('Add at least one glyph first.','dim');return;}
  {const e=cardErrors(design);if(e.length){log('Illegal card: '+e[0],'hit');return;}}
  if(S.hand.length>=12){log('Hand is full (12).','dim');return;}
  const name=$('#cardName').value.trim()||('Card '+(S.lib.length+1));
  S.lib.push({name,glyphs:cloneG(design)});
  S.hand.push(mk(name,design));
  log('Assembled "'+name+'" → hand.','sys');
  render();
};

function addToDeck(name,glyphs){
  {const e=cardErrors(glyphs);if(e.length){log('Illegal card "'+name+'": '+e[0],'hit');return;}}S.deck.push(mk(name,glyphs));if(!S.lib.some(c=>c.name===name))S.lib.push({name,glyphs:cloneG(glyphs)});log('"'+name+'" put on top of your deck.','sys');render();}
$('#addDeck').onclick=()=>{
  if(!design.length){log('Add at least one node first.','dim');return;}
  {const e=cardErrors(design);if(e.length){log('Illegal card: '+e[0],'hit');return;}}
  addToDeck($('#cardName').value.trim()||('Card '+(S.lib.length+1)),design);
};
$('#deckPile').onclick=drawTop;
$('#deckDraw').onclick=drawTop;
$('#deckShuffle').onclick=()=>{if(S.busy)return;shuffle(S.deck);log('Deck shuffled.','sys');render();};
$('#deckReset').onclick=()=>{if(S.busy)return;resetDeck();log('Deck reset to the sample cards.','sys');render();};
const dz=$('#deckZone');
dz.addEventListener('dragover',e=>{if(e.dataTransfer.types.includes('text/card')){e.preventDefault();dz.classList.add('over');}});
dz.addEventListener('dragleave',()=>dz.classList.remove('over'));
dz.addEventListener('drop',e=>{
  e.preventDefault();dz.classList.remove('over');if(S.busy)return;
  const id=+e.dataTransfer.getData('text/card');const i=S.hand.findIndex(c=>c.id===id);if(i<0)return;
  const c=S.hand.splice(i,1)[0];S.deck.push(c);log(c.name+' put on top of your deck.','sys');render();
});
function toQueue(card){
  if(S.busy)return;
  const i=S.hand.indexOf(card);if(i<0)return;
  if(S.queue.length>=8){log('Spell zone is full (8).','dim');return;}
  S.queue.push(S.hand.splice(i,1)[0]);render();
}

