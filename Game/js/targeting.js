/* ---------- targeting ---------- */
function markValid(f){
  const cells=document.querySelectorAll('#board .cell');
  cells.forEach((e,k)=>e.classList.toggle('valid',!f||matchType({cell:[Math.floor(k/5),k%5]},f)));
  $('#faceMe').classList.toggle('valid',!f||matchType({face:'me'},f));
  $('#faceOpp').classList.toggle('valid',!f||matchType({face:'opp'},f));
}
let TEST_PICKS=null; // when running tests: queue of answers for target prompts
function pickTarget(name,f=null){
  if(TEST_PICKS)return Promise.resolve(TEST_PICKS.length?TEST_PICKS.shift():null);
  return new Promise(res=>{
    targeting={res,f};
    document.body.classList.add('targeting');
    markValid(f);
    $('#skipBtn').hidden=false;
    $('#stackMsg').textContent=f?name+'. Click a highlighted spot.':'Choose a target for '+name+': click a zone or a player bar.';
  });
}
function choose(t){
  if(!targeting)return;
  const r=targeting.res;targeting=null;
  document.body.classList.remove('targeting');
  $('#skipBtn').hidden=true;
  $('#stackMsg').textContent='Resolving…';
  r(t);
}
function readStat(t,stat){
  if(!t)return 0;
  if(t.face){const w=t.face;return {hp:S.hp[w],maxhp:S.max[w],shield:S.sh[w],power:0}[stat]||0;}
  const u=S.board[t.cell[0]][t.cell[1]];if(!u)return 0;
  return {hp:u.hp,maxhp:u.max,shield:u.sh,power:u.atk||0}[stat]||0;
}
async function evalValue(v,anchor){
  if(!v)return 0;
  const p=v.p;const count=rows=>{let n=0;rows.forEach(r=>S.board[r].forEach(u=>{if(u)n++;}));return n;};
  let out=0;
  switch(p.mode){
    case 'num':out=+p.num||0;break;
    case 'pick':{
      const t=await pickTarget('Value: click a creature or player bar to read its '+VSTAT[p.stat]);
      out=readStat(t,p.stat);break;}
    case 'target':out=readStat(anchor,p.stat);break;
    case 'me':out=readStat({face:'me'},p.stat);break;
    case 'opp':out=readStat({face:'opp'},p.stat);break;
    case 'hand':out=S.hand.length;break;
    case 'gy':out=S.gy.length;break;
    case 'mine':out=count([2,3]);break;
    case 'enemy':out=count([0,1]);break;
  }
  log('Value ('+vlbl(p)+') = '+out+'.','dim');
  return out;
}
