/* ---------- rendering ---------- */
function chipsEl(gl){
  const w=el('div','chips');
  gl.forEach(g=>{const c=el('span','chip c-'+G[g.id].c,lbl(g));c.title=G[g.id].d;w.appendChild(c);});
  return w;
}
function cardEl(card,{drag=true,x=null,edit=false,num=null,dbl=false}={}){
  const c=el('div','card'); c.draggable=drag; c.dataset.id=card.id;
  c.appendChild(el('div','cn',card.name));
  c.appendChild(chipsEl(card.glyphs));
  c.appendChild(el('div','cpts',card.glyphs.length+' glyph'+(card.glyphs.length===1?'':'s')));
  if(num!=null)c.appendChild(el('div','qn',num));
  if(x){const b=el('button','x','✕');b.title='Back to hand';b.onclick=x;c.appendChild(b);}
  if(edit){const b=el('button','ed','✎');b.title='Load into designer';b.onclick=()=>{design=cloneG(card.glyphs);$('#cardName').value=card.name;renderDesign();};c.appendChild(b);}
  if(dbl)c.addEventListener('dblclick',()=>toQueue(card));
  c.addEventListener('dragstart',e=>{e.dataTransfer.setData('text/card',String(card.id));e.dataTransfer.effectAllowed='move';});
  return c;
}
function faceEl(who){
  const f=$(who==='me'?'#faceMe':'#faceOpp'); f.innerHTML='';
  f.appendChild(el('div','name',who==='me'?'You':'Opponent'));
  const bar=el('div','bar');const i=el('i');i.style.width=Math.max(0,Math.min(100,S.hp[who]/S.max[who]*100))+'%';bar.appendChild(i);f.appendChild(bar);
  f.appendChild(el('div','num','♥ '+S.hp[who]+'/'+S.max[who]+(S.sh[who]?'  🛡 '+S.sh[who]:'')));
  f.onclick=()=>choose({face:who});
}
function render(){
  const B=$('#board');B.innerHTML='';
  for(let r=0;r<4;r++){
    B.appendChild(el('div','rowlabel',NAMES[r]));
    for(let c=0;c<5;c++){
      const cell=el('div','cell '+(r<2?'opp':'mine'));
      const u=S.board[r][c];
      if(u){
        const d=el('div','unit');
        d.appendChild(el('div','un',u.name));
        const hb=el('div','hpbar');const i=el('i');i.style.width=(100*u.hp/u.max)+'%';hb.appendChild(i);d.appendChild(hb);
        const st=el('div','ustats');
        const pw=el('span','pw','⚔ '+(u.atk||0));pw.title='Power';
        const sh=el('span','sh',u.sh?'🛡 '+u.sh:'');sh.title='Shield';
        const hp=el('span','hp','♥ '+u.hp);hp.title='HP '+u.hp+' / '+u.max;
        st.append(pw,sh,hp);d.appendChild(st);
        cell.appendChild(d);
      }
      cell.onclick=()=>choose({cell:[r,c]});
      B.appendChild(cell);
    }
  }
  faceEl('me');faceEl('opp');
  if(targeting)markValid(targeting.f);
  const H=$('#handList');H.innerHTML='';
  S.hand.forEach(c=>H.appendChild(cardEl(c,{edit:true,dbl:true})));
  $('#handCount').textContent='('+S.hand.length+'/12)';
  $('#deckCount').textContent='('+S.deck.length+')';
  $('#deckPileN').textContent=S.deck.length;$('#deckPile').classList.toggle('empty',!S.deck.length);
  const DL=$('#deckList');DL.innerHTML='';
  if(!S.deck.length)DL.appendChild(el('span','muted','Empty. Add cards from the designer, saved cards, or drag a hand card here.'));
  [...S.deck].reverse().forEach((c,k)=>{
    const d=el('span','dc');d.appendChild(el('b','',String(k+1)));d.appendChild(document.createTextNode(c.name));
    d.title=c.glyphs.map(lbl).join(' → ')+'\n(double-click to draw this card)';
    d.ondblclick=()=>{if(S.busy||S.hand.length>=12)return;S.deck.splice(S.deck.indexOf(c),1);S.hand.push(c);log('You take '+c.name+' from the deck.','good');render();};
    DL.appendChild(d);
  });
  const Q=$('#spellList');Q.innerHTML='';
  for(let k=S.queue.length-1;k>=0;k--){const c=S.queue[k];Q.appendChild(cardEl(c,{drag:false,num:S.queue.length-k,x:()=>{if(S.busy)return;S.queue.splice(k,1);S.hand.push(c);render();}}));}
  if(!S.queue.length)Q.appendChild(el('div','muted','Drop cards here. The last card added resolves first (top of the list).'));
  const GY=$('#gyList');GY.innerHTML='';
  [...S.gy].reverse().forEach(c=>GY.appendChild(el('div','',c.name)));
  $('#gyCount').textContent='('+S.gy.length+')';
  $('#playBtn').disabled=S.busy||S.over||!S.queue.length;
  renderArmed();
}
S.max={me:100,opp:100};
function renderArmed(){
  const A=$('#armed');A.innerHTML='';
  if(!S.armed.length){A.appendChild(el('div','muted','None'));return;}
  S.armed.forEach(a=>{
    const nm={onhit:'On Hit',ondeath:'On Death',timer:'Timer ('+a.n+' left)',ondraw:'On Draw'}[a.type];
    A.appendChild(el('div','',nm+' → '+a.unit.map(lbl).join(' + ')+'  (from '+a.src+')'));
  });
}

