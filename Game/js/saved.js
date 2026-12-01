/* ---------- saved cards (local storage) ---------- */
const LS_KEY='glyphcast.savedCards';
function loadSaved(){try{const a=JSON.parse(localStorage.getItem(LS_KEY));return Array.isArray(a)?a:[];}catch(e){return [];}}
function storeSaved(a){try{localStorage.setItem(LS_KEY,JSON.stringify(a));return true;}catch(e){log('Could not save: browser storage is unavailable.','hit');return false;}}
/* ---------- readable text dump of a card ---------- */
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
/* ---------- import / export: cards as a .json file ---------- */
const FILE_FORMAT='glyphcast-cards';
const validCard=c=>c&&typeof c.name==='string'&&c.name.trim()&&Array.isArray(c.glyphs)&&c.glyphs.length&&c.glyphs.every(g=>g&&G[g.id]);
function cardsToJson(cards){
  return JSON.stringify({format:FILE_FORMAT,version:1,cards:cards.map(c=>({name:c.name,glyphs:c.glyphs.map(g=>({id:g.id,p:g.p}))}))},null,2);
}
/* accepts a full export file, a bare array of cards, or a single card; returns {cards, skipped} */
function parseCards(text){
  let d;try{d=JSON.parse(text);}catch(e){return {cards:[],skipped:0,error:'not valid JSON'};}
  const list=Array.isArray(d)?d:Array.isArray(d&&d.cards)?d.cards:d&&d.glyphs?[d]:null;
  if(!list)return {cards:[],skipped:0,error:'no cards found'};
  const cards=[];let skipped=0;
  list.forEach(c=>{
    if(!validCard(c)){skipped++;return;}
    cards.push({name:c.name.trim(),glyphs:c.glyphs.map(g=>({id:g.id,p:{...defaults(g.id),...(g.p&&typeof g.p==='object'?g.p:{})}}))});
  });
  return {cards,skipped};
}
function fileSafe(n){return String(n).replace(/[^\w\-]+/g,'_').replace(/^_+|_+$/g,'')||'card';}
function downloadFile(name,text){
  const url=URL.createObjectURL(new Blob([text],{type:'application/json'}));
  const a=document.createElement('a');a.href=url;a.download=name;document.body.appendChild(a);a.click();a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),1000);
}
function exportCards(cards,fname){
  if(!cards.length){log('Nothing to export.','dim');return;}
  downloadFile(fname+'.json',cardsToJson(cards));
  log('Exported '+cards.length+' card'+(cards.length>1?'s':'')+' to '+fname+'.json.','sys');
}
function importCards(text){
  const r=parseCards(text);
  if(r.error){log('Import failed: '+r.error+'.','hit');return 0;}
  if(!r.cards.length){log('Import: no valid cards'+(r.skipped?' ('+r.skipped+' skipped)':'')+'.','hit');return 0;}
  const names=new Set(r.cards.map(c=>c.name));
  const a=loadSaved().filter(c=>c&&!names.has(c.name));
  r.cards.forEach(c=>a.push(c));
  if(storeSaved(a)){log('Imported '+r.cards.length+' card'+(r.cards.length>1?'s':'')+(r.skipped?' ('+r.skipped+' skipped)':'')+'.','sys');renderSaved();}
  return r.cards.length;
}
const currentCard=()=>design.length?[{name:$('#cardName').value.trim()||'(unnamed)',glyphs:cloneG(design)}]:[];
$('#exportCard').onclick=()=>{const c=currentCard();exportCards(c,fileSafe(c.length?c[0].name:'card'));};
$('#exportAll').onclick=()=>exportCards(loadSaved().filter(validCard),'glyphcast-cards');
$('#importCards').onclick=()=>$('#importFile').click();
$('#importFile').onchange=async e=>{
  for(const f of e.target.files)importCards(await f.text());
  e.target.value='';
};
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
    const x=el('button','','Export');x.onclick=()=>exportCards([c],fileSafe(c.name));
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

