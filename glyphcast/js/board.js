/* ---------- object-type filtering ---------- */
function matchType(t,f){
  if(!t)return false;
  if(t.face){
    if(!['player','unit','any'].includes(f.kind))return false;
    return f.side==='any'||(f.side==='mine')===(t.face==='me');
  }
  const [r,c]=t.cell, mine=r>=2, u=S.board[r][c];
  if(f.side!=='any'&&(f.side==='mine')!==mine)return false;
  if(f.kind==='creature'||f.kind==='unit')return !!u;
  if(f.kind==='empty')return !u;
  return f.kind==='zone'||f.kind==='any';
}
function candidates(f){
  const out=[];
  for(let r=0;r<4;r++)for(let c=0;c<5;c++)if(matchType({cell:[r,c]},f))out.push({cell:[r,c]});
  ['opp','me'].forEach(w=>{if(matchType({face:w},f))out.push({face:w});});
  return out;
}
async function chooseTarget(name,f,random){
  const pool=candidates(f);
  if(!pool.length){log(name+': no valid '+tlbl(f)+' to target.','dim');return null;}
  if(random)return pool[Math.floor(Math.random()*pool.length)];
  while(true){
    const t=await pickTarget(name+': pick '+(/^[aeiou]/.test(tlbl(f))?'an ':'a ')+tlbl(f),f);
    if(!t)return null;
    if(matchType(t,f))return t;
    log('That is not a valid '+tlbl(f)+'.','dim');
  }
}
function randomTarget(){
  const pool=[];
  for(let r=0;r<2;r++)for(let c=0;c<5;c++)if(S.board[r][c])pool.push({cell:[r,c]});
  pool.push({face:'opp'});
  return pool[Math.floor(Math.random()*pool.length)];
}
function setStack(card,msg){
  $('#stackName').textContent=card?card.name:'Idle';
  const w=$('#stackChips');w.innerHTML='';stackChips=[];
  if(card)card.glyphs.forEach(g=>{const c=el('span','chip c-'+G[g.id].c,lbl(g));w.appendChild(c);stackChips.push(c);});
  $('#stackMsg').textContent=msg||'';
}
const hi=i=>stackChips.forEach((c,k)=>c.classList.toggle('on',k===i));

/* ---------- board helpers ---------- */
function neighbors([r,c]){
  return [[r-1,c],[r+1,c],[r,c-1],[r,c+1]].filter(([a,b])=>a>=0&&a<4&&b>=0&&b<5);
}
function expand(anchor,st){
  if(anchor.face)return [anchor];
  const [r,c]=anchor.cell;const set=new Map();const add=(a,b)=>set.set(a+','+b,[a,b]);
  add(r,c);
  const side=r<2?[0,1]:[2,3];
  if(st.area==='column')side.forEach(rr=>add(rr,c));
  if(st.area==='row')for(let cc=0;cc<5;cc++)add(r,cc);
  if(st.pierce)for(let rr=0;rr<4;rr++)add(rr,c);
  if(st.adj)neighbors([r,c]).forEach(([a,b])=>add(a,b));
  return [...set.values()].map(cell=>({cell}));
}
const flashCell=([r,c])=>{const cells=document.querySelectorAll('#board .cell');const e=cells[r*5+c];if(e){e.classList.remove('flash');void e.offsetWidth;e.classList.add('flash');}};

