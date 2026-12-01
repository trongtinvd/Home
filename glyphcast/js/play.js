/* ---------- play ---------- */
async function playAll(){
  if(S.busy||S.over||!S.queue.length)return;
  S.busy=true;S.playNo++;
  log('— Play '+S.playNo+' —','sys');
  render();
  while(S.queue.length&&!S.over){
    const card=S.queue.pop();
    render();
    setStack(card,'Resolving…');
    log('Resolving '+card.name+'.','sys');
    const bad=cardErrors(card.glyphs);
    if(bad.length){log(card.name+' fizzles: illegal card. '+bad[0],'hit');S.gy.push(card);render();await sleep(speed);continue;}
    await runGlyphs(card.glyphs,{top:true});
    hi(-1);
    S.gy.push(card);
    render();
    await sleep(speed);
  }
  S.busy=false;
  if(!S.over)setStack(null,'Nothing on the stack. Drag cards into the spell zone and press Play.');
  render();
}
$('#playBtn').onclick=playAll;

