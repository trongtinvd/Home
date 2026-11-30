async function runTests(){
  if(S.busy)return;
  const keep=JSON.stringify({S,design}),keepSpeed=speed;
  speed=0;LOG_MUTE=true;
  const res=[];
  for(const t of TESTS){
    resetBoard();S.hand=[];S.queue=[];S.gy=[];S.deck=[];S.armed=[];TEST_LOG.length=0;
    try{await t.fn();res.push([t.name,true,'']);}
    catch(e){res.push([t.name,false,e instanceof Fail?e.message:'Crash: '+e.message]);}
    TEST_PICKS=null;
  }
  LOG_MUTE=false;speed=keepSpeed;
  const k=JSON.parse(keep);Object.keys(S).forEach(x=>delete S[x]);Object.assign(S,k.S);design=k.design;S.busy=false;
  renderDesign();render();setStack(null,'Nothing on the stack. Drag cards into the spell zone and press Play.');
  const pass=res.filter(r=>r[1]).length;
  $('#testSum').textContent=pass+' / '+res.length+' passed';$('#testSum').className=pass===res.length?'ok':'no';
  const L=$('#testList');L.innerHTML='';
  res.sort((a,b)=>a[1]-b[1]).forEach(([n,p,m])=>{const d=el('div','tr');d.appendChild(el('span',p?'ok':'no',p?'✔':'✖'));const t=el('span','',n);d.appendChild(t);if(m)d.appendChild(el('span','tmsg','— '+m));L.appendChild(d);});
  log('Tests: '+pass+'/'+res.length+' passed.',pass===res.length?'good':'hit');
  return res;
}
$('#runTests').onclick=runTests;
