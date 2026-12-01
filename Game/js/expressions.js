/* ---------- evaluating nodes as functions ---------- */
/* Per-card state: the most recent target picked on the card (read by Copy target). */
let CTX={last:null};
const tname=t=>!t?'nothing':t.face?(t.face==='me'?'you':'the opponent'):((S.board[t.cell[0]][t.cell[1]]||{}).name||'empty zone '+NAMES[t.cell[0]].toLowerCase()+' #'+(t.cell[1]+1));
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
/* Evaluate a target node. Gives {cell:[r,c]} or {face:'me'|'opp'}, or null (no target). for = name of the node asking, for the prompt. */
async function evalTgt(e,forName){
  if(!e)return null;
  let t=null;
  if(e.id==='tme')t={face:'me'};
  else if(e.id==='topp')t={face:'opp'};
  else if(e.id==='copyt'){t=CTX.last;log('Copy target → '+tname(t)+'.','dim');return t;}
  else{
    const ty=(e.args||[])[0];
    t=await chooseTarget(forName,ty?{...ty.p}:{side:'any',kind:'any'},e.id==='auto');
  }
  if(t)CTX.last=t;
  return t;
}
const nameOf=t=>!t?'':t.face?(t.face==='me'?'You':'Opponent'):((S.board[t.cell[0]][t.cell[1]]||{}).name||'');
/* Evaluate a value tree. want = 'num' or 'str'. */
async function evalExpr(e,want,fallback){
  if(!e)return fallback;
  let v;
  if(e.id==='value')v=await evalValue(e);
  else if(e.id==='string'){
    const p=e.p;v=p.mode==='text'?String(p.text||''):p.mode==='name'?nameOf(await evalTgt((e.args||[])[0],'String (name)')):'';
    log('String ('+slbl(p)+') = "'+v+'".','dim');
  }
  else if(e.id==='groupstat')v=evalGroup(e.p);
  else if(e.id==='round'){
    const a=await evalExpr((e.args||[])[0],'num',0);
    v=e.p.mode==='down'?Math.floor(a):e.p.mode==='near'?Math.round(a):Math.ceil(a);
    log('Round '+RND[e.p.mode]+': '+(+a.toFixed(3))+' → '+v+'.','dim');
  }
  else if(e.id==='math2'){
    const a=await evalExpr(e.args[0],'num',0), b=await evalExpr(e.args[1],'num',0);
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
  else return fallback;
  if(want==='num')return typeof v==='number'&&!isNaN(v)?v:0; // a String never turns into a number
  return String(typeof v==='number'?+v.toFixed(3):v);
}
/* Turn the flat node list into function-call trees: each node gets .args = [input trees] (null = missing input). */
function parseCard(list){
  let i=0;
  const node=()=>{const n={...list[i]};if(n._i==null)n._i=i;i++;n.args=argsOf(n).map(([w])=>i<list.length&&fits(w,list[i].id)?node():null);return n;};
  const out=[];
  while(i<list.length)out.push(node());
  return out;
}
