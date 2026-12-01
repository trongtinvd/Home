/* ---------- tests ----------
   Each test starts from a fresh board (the default 7 creatures, 100 HP each).
   play(glyphs, picks) resolves one card; picks answers its target prompts in order (null = skip). */
const TESTS=[];const test=(name,fn)=>TESTS.push({name,fn});
class Fail extends Error{}
const ok=(c,m)=>{if(!c)throw new Fail(m);};
const eq=(a,b,m)=>{if(a!==b){const A=JSON.stringify(a),B=JSON.stringify(b);throw new Fail(A.length+B.length>80?m:m+' (expected '+B+', got '+A+')');}};
const unitsOn=side=>S.board.slice(side==='enemy'?0:2,side==='enemy'?2:4).flat().filter(Boolean);
const boardSig=()=>JSON.stringify([S.board,S.hp,S.sh]);
async function play(glyphs,picks=[]){
  TEST_PICKS=[...picks];S.queue=[mk('Test card',glyphs)];
  await playAll();
  const left=TEST_PICKS.length;TEST_PICKS=null;return {leftover:left};
}
const legal=gl=>cardErrors(gl).length===0;
const T=(side,kind)=>I('objtype',{side,kind});
const AUTO=(side,kind)=>[I('auto'),T(side,kind)];
const PICK=(side,kind)=>side?[I('manual'),T(side,kind)]:[I('manual')];
const OPP=[I('topp')];
/* Summon(Zone, Name, Power, HP) and Magic damage(Target, Damage); the target defaults to a random empty zone of mine / the opponent */
const SUM=(name='X',pw=1,hp=1,zone=AUTO('mine','empty'))=>[I('summon'),...zone,I('string',{text:name}),V(pw),V(hp)];
const MD=(n,tgt=OPP)=>[I('magicdmg'),...tgt,V(n)];

