/* ---------- saved cards (local storage) ---------- */
const LS_KEY='glyphcast.savedCards';
function loadSaved(){try{const a=JSON.parse(localStorage.getItem(LS_KEY));return Array.isArray(a)?a:[];}catch(e){return [];}}
function storeSaved(a){try{localStorage.setItem(LS_KEY,JSON.stringify(a));return true;}catch(e){log('Could not save: browser storage is unavailable.','hit');return false;}}
/* ---------- export: readable text + JSON, for pasting into a chat ---------- */
function paramText(g){
  return (P[g.id]||[]).filter(([,,,,,show])=>!show||show(g.p)).map(([k,label,,type,opts])=>{
    let v=g.p[k];if(type==='select'&&opts){const o=opts.find(([val])=>val===v);if(o)v=o[1];}
    return label+': '+(typeof v==='string'&&type==='text'?'"'+v+'"':v);}).join(', ');
}
function cardText(c){
  const gl=c.glyphs,an=analyze(gl),errs=cardErrors(gl),out=[];
  out.push('Card: '+(c.name||'(unnamed)')+(errs.length?'  [ILLEGAL]':''));
  gl.forEach((g,i)=>{
    const a=an[i],pt=paramText(g);
    out.push('  '.repeat(a.depth+1)+(i+1)+'. '+(a.role?a.role.replace('→ ','')+' ← ':'')+G[g.id].n+(pt?' ('+pt+')':''));
    a.warn.forEach(w=>out.push('  '.repeat(a.depth+2)+'⚠ '+w));
  });
  errs.forEach(e=>out.push('  ✖ '+e));
  out.push('  JSON: '+JSON.stringify({name:c.name,glyphs:gl.map(g=>({id:g.id,p:g.p}))}));
  return out.join('\n');
}
function exportText(cards){
  const used=[...new Set(cards.flatMap(c=>c.glyphs.map(g=>g.id)))];
  return ['Glyphcast cards ('+cards.length+')','Cards play top to bottom; indented nodes are inputs of the node above them.','',
    cards.map(cardText).join('\n\n'),'','Nodes used:',...used.map(id=>'- '+G[id].n+' ['+G[id].c+']: '+G[id].d)].join('\n');
}
async function showExport(cards){
  if(!cards.length){log('Nothing to export.','dim');return;}
  const t=exportText(cards),ta=$('#exportText');
  ta.value=t;$('#exportBox').hidden=false;ta.focus();ta.select();
  $('#exportMsg').textContent=(await copyText(t))?'Copied to clipboard.':'Press Ctrl+C to copy.';
}
async function copyText(t){
  try{await navigator.clipboard.writeText(t);return true;}
  catch(e){try{$('#exportText').select();return document.execCommand('copy');}catch(e2){return false;}}
}
$('#exportCard').onclick=()=>showExport(design.length?[{name:$('#cardName').value.trim()||'(unnamed)',glyphs:cloneG(design)}]:[]);
$('#exportAll').onclick=()=>showExport(loadSaved().filter(c=>c&&c.name&&Array.isArray(c.glyphs)&&c.glyphs.every(g=>G[g.id])));
$('#exportCopy').onclick=async()=>{$('#exportMsg').textContent=(await copyText($('#exportText').value))?'Copied to clipboard.':'Press Ctrl+C to copy.';};
$('#exportClose').onclick=()=>{$('#exportBox').hidden=true;};
$('#exportBox').onclick=e=>{if(e.target.id==='exportBox')$('#exportBox').hidden=true;};
function renderSaved(){
  const L=$('#savedList');L.innerHTML='';
  const a=loadSaved().filter(c=>c&&c.name&&Array.isArray(c.glyphs)&&c.glyphs.every(g=>G[g.id]));
  if(!a.length){L.appendChild(el('div','muted','No saved cards yet. Design one and press Save card.'));return;}
  a.forEach((c,i)=>{
    const row=el('div','sv');
    row.appendChild(el('span','nm',c.name));
    const bad=cardErrors(c.glyphs);
    if(bad.length){const b=el('span','bad','ILLEGAL');b.title=bad.join('\n');row.appendChild(b);}
    const ch=chipsEl(c.glyphs);ch.style.flex='1';row.appendChild(ch);
    const h=el('button','','To hand');h.onclick=()=>{
      if(S.hand.length>=12){log('Hand is full (12).','dim');return;}
      if(cardErrors(c.glyphs).length)return;
      S.lib.push({name:c.name,glyphs:cloneG(c.glyphs)});S.hand.push(mk(c.name,c.glyphs));log('"'+c.name+'" added to hand.','sys');render();};
    const dk=el('button','','To deck');dk.onclick=()=>addToDeck(c.name,c.glyphs);
    const x=el('button','','Export');x.onclick=()=>showExport([c]);
    const e=el('button','','Edit');e.onclick=()=>{design=cloneG(c.glyphs);$('#cardName').value=c.name;renderDesign();};
    const d=el('button','','✕');d.title='Delete saved card';d.onclick=()=>{a.splice(i,1);storeSaved(a);renderSaved();};
    if(bad.length){h.disabled=dk.disabled=true;h.title=dk.title='Illegal card: press Edit and fix it first';}
    row.append(h,dk,x,e,d);L.appendChild(row);
  });
}
$('#saveCard').onclick=()=>{
  if(!design.length){log('Add at least one glyph first.','dim');return;}
  const name=$('#cardName').value.trim()||('Card '+(loadSaved().length+1));
  const a=loadSaved().filter(c=>c&&c.name!==name);
  a.push({name,glyphs:cloneG(design)});
  if(storeSaved(a)){log('Saved "'+name+'" to local storage.','sys');renderSaved();}
};

