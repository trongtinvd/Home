/* ---------- play ---------- */
async function playAll(){
  if(S.busy||S.over||!S.queue.length)return;
  S.busy=true;S.playNo++;guard=0;
  log('— Play '+S.playNo+' —','sys');
  render();
  while(S.queue.length&&!S.over){
    const card=S.queue.pop();
    render();
    setStack(card,'Resolving…');
    log('Resolving '+card.name+'.','sys');
    const bad=cardErrors(card.glyphs);
    if(bad.length){log(card.name+' fizzles: illegal card. '+bad[0],'hit');S.gy.push(card);render();await sleep(speed);continue;}
    const ll=card.glyphs.find(g=>g.id==='lifelink');
    const ctx={name:card.name,lifelink:ll||null,amp:0,rebound:false,destroyed:false};
    await runGlyphs(card.glyphs,ctx,{top:true});
    await drain();
    hi(-1);
    if(ctx.destroyed){log(card.name+' is destroyed.','dim');}
    else if(ctx.rebound&&S.hand.length<12){S.hand.push(card);}
    else S.gy.push(card);
    render();
    await sleep(speed);
  }
  if(!S.over){
    for(const a of S.armed){if(a.type==='timer'&&a.at<S.playNo)a.n--;}
    const due=S.armed.filter(a=>a.type==='timer'&&a.at<S.playNo&&a.n<=0);
    S.armed=S.armed.filter(a=>!due.includes(a));
    for(const a of due)fireQ.push({a,origin:null});
    if(due.length){setStack(null,'Timers fire…');await drain();}
  }
  S.busy=false;
  if(!S.over)setStack(null,'Nothing on the stack. Drag cards into the spell zone and press Play.');
  render();
}
$('#playBtn').onclick=playAll;

