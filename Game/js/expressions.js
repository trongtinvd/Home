/* Group stat: one stat read from every creature in a group, combined into one number. */
function evalGroup(p){
  const rows=p.group==='enemy'?[0,1]:p.group==='mine'?[2,3]:[0,1,2,3];
  const vals=[];rows.forEach(r=>S.board[r].forEach(u=>{if(u)vals.push({hp:u.hp,maxhp:u.max,shield:u.sh,power:u.atk||0}[p.stat]||0);}));
  let out=0;
  if(p.agg==='count')out=vals.length;
  else if(vals.length){
    if(p.agg==='max')out=Math.max(...vals);
    else if(p.agg==='min')out=Math.min(...vals);
    else{const t=vals.reduce((a,b)=>a+b,0);out=p.agg==='sum'?t:t/vals.length;}
  }
  log('Group stat ('+glbl(p)+') = '+(+out.toFixed(3))+(vals.length||p.agg==='count'?'':' (no creatures)')+'.','dim');
  return out;
}
async function evalStr(v,anchor){
  const p=v.p;let out='';
  const nameOf=t=>!t?'':t.face?(t.face==='me'?'You':'Opponent'):((S.board[t.cell[0]][t.cell[1]]||{}).name||'');
  if(p.mode==='text')out=String(p.text||'');
  else if(p.mode==='pick')out=nameOf(await pickTarget('String: click a creature or player bar to read its name'));
  else out=nameOf(anchor);
  log('String ('+slbl(p)+') = "'+out+'".','dim');
  return out;
}
/* Evaluate an expression tree. want = 'num' or 'str'. */
async function evalExpr(e,want,anchor,fallback){
  if(!e)return fallback;
  let v;
  if(e.id==='value')v=await evalValue(e,anchor);
  else if(e.id==='string')v=await evalStr(e,anchor);
  else if(e.id==='groupstat')v=evalGroup(e.p);
  else if(e.id==='round'){
    const a=await evalExpr((e.args||[])[0],'num',anchor,0);
    v=e.p.mode==='down'?Math.floor(a):e.p.mode==='near'?Math.round(a):Math.ceil(a);
    log('Round '+RND[e.p.mode]+': '+(+a.toFixed(3))+' → '+v+'.','dim');
  }
  else{
    const a=await evalExpr(e.args[0],'num',anchor,0), b=await evalExpr(e.args[1],'num',anchor,0);
    switch(e.p.op){
      case 'add':v=a+b;break; case 'sub':v=a-b;break; case 'mul':v=a*b;break;
      case 'div':v=b===0?0:a/b;break; case 'mod':v=b===0?0:a%b;break;
      case 'pow':v=Math.pow(a,b);break;
      case 'log':v=(a<=0||b<=0||b===1)?0:Math.log(a)/Math.log(b);break;
      case 'min':v=Math.min(a,b);break; case 'max':v=Math.max(a,b);break;
    }
    if(!isFinite(v))v=0;
    log('Math: '+a+' '+OPS[e.p.op]+' '+b+' = '+(+v.toFixed(3))+'.','dim');
  }
  if(want==='num')return typeof v==='number'&&!isNaN(v)?v:0; // a String never turns into a number
  return String(typeof v==='number'?+v.toFixed(3):v);
}
/* Fold input nodes into the ability that reads them: ability.args = [expression trees]. */
function pairValues(list){
  const out=[];let i=0;
  const node=()=>{const n={...list[i]};if(n._i==null)n._i=i;i++;if(ARGS[n.id]&&!n.args)n.args=ARGS[n.id].map(([w])=>parse(w));return n;};
  /* an ability slot (Then): any Target nodes in front of it, then the ability itself */
  const parseEff=()=>{
    const mods=[];
    while(i<list.length&&TGT.has(list[i].id))mods.push(node());
    const eff=i<list.length&&G[list[i].id]&&G[list[i].id].c==='effect'?node():null;
    return mods.length||eff?{blk:true,mods,eff}:null;
  };
  const parse=(want)=>{
    if(want==='eff')return parseEff();
    if(i>=list.length||!fits(want,list[i].id))return null;
    return node();
  };
  while(i<list.length){
    const g={...list[i]};if(g._i==null)g._i=i;i++;
    if(ARGS[g.id]&&!EXPR.has(g.id)&&!g.args)g.args=ARGS[g.id].map(([w])=>parse(w));
    else if(EXPR.has(g.id)&&ARGS[g.id]&&!g.args)g.args=ARGS[g.id].map(([w])=>parse(w));
    out.push(g);
  }
  return out;
}
