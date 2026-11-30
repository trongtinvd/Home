/* ---------- drag to spell zone ---------- */
const sz=$('#spellZone');
sz.addEventListener('dragover',e=>{e.preventDefault();sz.classList.add('over');});
sz.addEventListener('dragleave',()=>sz.classList.remove('over'));
sz.addEventListener('drop',e=>{
  e.preventDefault();sz.classList.remove('over');
  if(S.busy)return;
  const id=+e.dataTransfer.getData('text/card');
  const i=S.hand.findIndex(c=>c.id===id);
  if(i<0)return;
  if(S.queue.length>=8){log('Spell zone is full (8).','dim');return;}
  S.queue.push(S.hand.splice(i,1)[0]);render();
});
$('#gyBack').onclick=()=>{if(S.busy)return;while(S.gy.length&&S.hand.length<12)S.hand.push(S.gy.shift());render();};
$('#speedSel').onchange=e=>speed=+e.target.value;
$('#resetBtn').onclick=()=>{if(targeting)choose(null);resetBoard();log('Board reset.','sys');setStack(null,'Board reset.');render();};
$('#skipBtn').onclick=()=>choose(null);

