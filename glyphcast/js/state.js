/* ---------- state ---------- */
const NAMES=['Opponent back row','Opponent front row','My front row','My back row'];
let uidN=1; const uid=()=>uidN++;
let S={hand:[],queue:[],gy:[],lib:[],deck:[]}; let design=[]; let targeting=null; let fireQ=[]; let guard=0; let stackChips=[];
function resetBoard(){
  S.board=[0,1,2,3].map(()=>[null,null,null,null,null]);
  S.hp={me:100,opp:100}; S.sh={me:0,opp:0}; S.armed=[]; S.over=false; S.busy=false; S.playNo=0;
  const u=(n,atk,hp)=>({name:n,atk,hp,max:hp,sh:0});
  S.board[1][0]=u('Goblin',3,6); S.board[1][2]=u('Training Dummy',0,12); S.board[1][3]=u('Cultist',2,6);
  S.board[0][1]=u('Imp',2,5); S.board[0][2]=u('Totem',4,8); S.board[0][4]=u('Wraith',5,7);
  S.board[2][3]=u('Squire',2,6);
  fireQ=[];
}
resetBoard();

const mk=(name,gl)=>({id:uid(),name,glyphs:cloneG(gl)});
function addPresets(){
  const PR=[
    ['Heavy Hit',[I('heavy'),I('damage')]],
    ['Storm Rod',[I('chain'),I('multicast',{count:2}),I('damage',{dmg:1}),I('damage',{dmg:1})]],
    ['Time Bomb',[I('timer',{turns:2}),I('column'),I('heavy'),I('damage')]],
    ['Siphon',[I('lifelink'),I('damage'),I('damage')]]
  ];
  PR.forEach(([n,g])=>{S.lib.push({name:n,glyphs:cloneG(g)}); S.hand.push(mk(n,g));});
}
/* ---------- sample deck (built only from the visible nodes) ---------- */
const V=n=>I('value',{mode:'num',num:n});
const SAMPLES=[
  ['Fire Bolt',      [I('manual'),I('magicdmg'),V(4)]],
  ['Wild Spark',     [I('auto'),I('magicdmg'),V(2)]],
  ['Executioner',    [I('manual'),I('magicdmg'),I('value',{mode:'target',stat:'hp'})]],
  ['Swarm Breaker',  [I('auto'),I('magicdmg'),I('value',{mode:'enemy'})]],
  ['Grave Fury',     [I('manual'),I('magicdmg'),I('math2',{op:'add'}),I('value',{mode:'gy'}),V(1)]],
  ['Life Tax',       [I('manual'),I('magicdmg'),I('math2',{op:'div'}),I('value',{mode:'opp',stat:'hp'}),V(10)]],
  ['Call Wolf',      [I('manual'),I('summon'),I('string',{mode:'text',text:'Wolf'}),V(2),V(3)]],
  ['Stone Golem',    [I('auto'),I('summon'),I('string',{mode:'text',text:'Golem'}),I('math2',{op:'mul'}),V(2),V(3),V(8)]],
  ['Doppelganger',   [I('manual'),I('summon'),I('string',{mode:'pick'}),I('value',{mode:'pick',stat:'power'}),I('value',{mode:'pick',stat:'hp'})]],
  ['Backstab',       [I('auto'),I('objtype',{side:'enemy',kind:'player'}),I('magicdmg'),I('groupstat',{group:'enemy',agg:'max',stat:'power'})]],
  ['Twin Sprites',   [I('auto'),I('summon'),I('string',{mode:'text',text:'Sprite'}),V(1),V(1),I('auto'),I('summon'),I('string',{mode:'text',text:'Sprite'}),V(1),V(1)]]
];
const shuffle=a=>{for(let i=a.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[a[i],a[j]]=[a[j],a[i]];}return a;};
function resetDeck(){S.deck=shuffle(SAMPLES.map(([n,g])=>mk(n,g)));SAMPLES.forEach(([n,g])=>{if(!S.lib.some(c=>c.name===n))S.lib.push({name:n,glyphs:cloneG(g)});});}
function drawTop(){
  if(S.busy)return false;
  if(!S.deck.length){log('Your deck is empty.','dim');return false;}
  if(S.hand.length>=12){log('Hand is full (12).','dim');return false;}
  const c=S.deck.pop();S.hand.push(c);log('You draw '+c.name+'.','good');fire('ondraw',null);render();return true;
}

let LOG_MUTE=false;const TEST_LOG=[];
function log(m,cls){if(LOG_MUTE){TEST_LOG.push(m);return;}const d=el('div',cls||'',m);const L=$('#log');L.appendChild(d);L.scrollTop=L.scrollHeight;}

