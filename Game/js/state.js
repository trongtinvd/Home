/* ---------- state ---------- */
const NAMES=['Opponent back row','Opponent front row','My front row','My back row'];
let uidN=1; const uid=()=>uidN++;
let S={hand:[],queue:[],gy:[],lib:[],deck:[]}; let design=[]; let targeting=null; let stackChips=[];
function resetBoard(){
  S.board=[0,1,2,3].map(()=>[null,null,null,null,null]);
  S.hp={me:100,opp:100}; S.sh={me:0,opp:0}; S.over=false; S.busy=false; S.playNo=0;
  const u=(n,atk,hp)=>({name:n,atk,hp,max:hp,sh:0});
  S.board[1][0]=u('Goblin',3,6); S.board[1][2]=u('Training Dummy',0,12); S.board[1][3]=u('Cultist',2,6);
  S.board[0][1]=u('Imp',2,5); S.board[0][2]=u('Totem',4,8); S.board[0][4]=u('Wraith',5,7);
  S.board[2][3]=u('Squire',2,6);
}
resetBoard();

const mk=(name,gl)=>({id:uid(),name,glyphs:cloneG(gl)});
/* ---------- sample deck (built only from the visible nodes) ---------- */
const V=n=>I('value',{mode:'num',num:n});
const T_=(side,kind)=>I('objtype',{side,kind});
const ZONE=()=>[I('auto'),T_('mine','empty')]; // a random empty zone on my side
const SAMPLES=[
  ['Fire Bolt',      [I('magicdmg'),I('manual'),V(4)]],
  ['Wild Spark',     [I('magicdmg'),I('auto'),V(2)]],
  ['Executioner',    [I('magicdmg'),I('manual'),I('value',{mode:'stat',stat:'hp'}),I('copyt')]],
  ['Swarm Breaker',  [I('magicdmg'),I('auto'),I('value',{mode:'enemy'})]],
  ['Grave Fury',     [I('magicdmg'),I('manual'),I('math2',{op:'add'}),I('value',{mode:'gy'}),V(1)]],
  ['Life Tax',       [I('magicdmg'),I('manual'),I('math2',{op:'div'}),I('value',{mode:'stat',stat:'hp'}),I('topp'),V(10)]],
  ['Call Wolf',      [I('summon'),I('manual'),T_('mine','empty'),I('string',{mode:'text',text:'Wolf'}),V(2),V(3)]],
  ['Stone Golem',    [I('summon'),...ZONE(),I('string',{mode:'text',text:'Golem'}),I('math2',{op:'mul'}),V(2),V(3),V(8)]],
  ['Doppelganger',   [I('summon'),I('manual'),T_('mine','empty'),I('string',{mode:'name'}),I('manual'),T_('any','unit'),I('value',{mode:'stat',stat:'power'}),I('copyt'),I('value',{mode:'stat',stat:'hp'}),I('copyt')]],
  ['Backstab',       [I('magicdmg'),I('topp'),I('groupstat',{group:'enemy',agg:'max',stat:'power'})]],
  ['Twin Sprites',   [I('summon'),...ZONE(),I('string',{mode:'text',text:'Sprite'}),V(1),V(1),I('summon'),...ZONE(),I('string',{mode:'text',text:'Sprite'}),V(1),V(1)]]
];
const shuffle=a=>{for(let i=a.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[a[i],a[j]]=[a[j],a[i]];}return a;};
function resetDeck(){S.deck=shuffle(SAMPLES.map(([n,g])=>mk(n,g)));SAMPLES.forEach(([n,g])=>{if(!S.lib.some(c=>c.name===n))S.lib.push({name:n,glyphs:cloneG(g)});});}
function drawTop(){
  if(S.busy)return false;
  if(!S.deck.length){log('Your deck is empty.','dim');return false;}
  if(S.hand.length>=12){log('Hand is full (12).','dim');return false;}
  const c=S.deck.pop();S.hand.push(c);log('You draw '+c.name+'.','good');render();return true;
}

let LOG_MUTE=false;const TEST_LOG=[];
function log(m,cls){if(LOG_MUTE){TEST_LOG.push(m);return;}const d=el('div',cls||'',m);const L=$('#log');L.appendChild(d);L.scrollTop=L.scrollHeight;}

