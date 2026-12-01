/* ---------- glyph data ----------
   Every node is a function: it reads the nodes right below it as its inputs (in order) and gives back one result.
   Abilities give back 1 (success) or 0 (fail). Targets give back a target. Values give back a number or text. */
const G={};
const CATS=[['effect','Effects'],['target','Targets'],['value','Values']];
function def(id,n,c,d){G[id]={id,n,c,d};}
// params: [key, label, default, type, options, show-if]
const P={
  summon:[],magicdmg:[],then:[],
  manual:[],auto:[],tme:[],topp:[],copyt:[],
  objtype:[['side','Side','enemy','select',[['any','Any side'],['enemy','Enemy'],['mine','Mine']]],
           ['kind','Kind','creature','select',[['creature','Creature'],['player','Player'],['unit','Creature or player'],['empty','Empty zone'],['zone','Any zone'],['any','Anything (zone or player)']]]],
  value:[['mode','Source','num','select',[['num','Number'],['stat','Stat of a target'],['hand','Cards in hand'],['gy','Cards in graveyard'],['mine','My creatures'],['enemy','Enemy creatures']]],
         ['stat','Stat','hp','select',[['hp','HP'],['power','Power'],['maxhp','Max HP'],['shield','Shield']],p=>p.mode==='stat'],
         ['num','Number',3,'number',null,p=>p.mode==='num']],
  string:[['mode','Source','text','select',[['text','Typed text'],['name','Name of a target']]],
          ['text','Text','Creature','text',null,p=>p.mode==='text']],
  groupstat:[['group','Group','enemy','select',[['enemy','Enemy creatures'],['mine','My creatures'],['all','All creatures']]],
             ['agg','Combine','max','select',[['max','Greatest'],['min','Lowest'],['sum','Total'],['avg','Average'],['count','Count']]],
             ['stat','Stat','power','select',[['power','Power'],['hp','HP'],['maxhp','Max HP'],['shield','Shield']],p=>p.agg!=='count']],
  round:[['mode','Round','up','select',[['up','Up'],['down','Down'],['near','To nearest']]]],
  math2:[['op','Operation','add','select',[['add','A + B'],['sub','A − B'],['mul','A × B'],['div','A ÷ B'],['mod','A mod B'],['pow','A ^ B (power)'],['log','log of A, base B'],['min','min(A, B)'],['max','max(A, B)']]]],
};
def('summon','Summon','effect','Summon(Zone, Name, Power, HP). Creates a creature on the Zone target. Fails if there is no target or it is not an empty zone (a player, or a zone with a creature). Power and HP are rounded down; with 0 or less HP it enters and dies at once.');
def('magicdmg','Magic damage','effect','Magic damage(Target, Damage). Deals Damage (rounded down) to the target. Fails if there is no target or it is an empty zone. 0 damage still counts as a success.');
def('then','Then','effect','Then(A, B). Runs ability A; only if it succeeds runs ability B. Succeeds only if both succeed. Can be nested: Then, Then, A, B, C.');
def('manual','Target','target','Gives a target you pick. Without an Object type below it, anything can be picked (any zone or player).');
def('auto','Auto target','target','Gives a random target from anything (any zone or player). An Object type below it limits what it can pick.');
def('tme','Me','target','Gives you (your player) as the target.');
def('topp','Opponent','target','Gives the opponent (their player) as the target.');
def('copyt','Copy target','target','Gives the most recent target already picked on this card, without picking again. Nothing picked yet: no target.');
def('objtype','Object type','target','Optional input of Target / Auto target: what it is allowed to pick (side + kind).');
def('value','Value','value','A number: typed in, a stat of a target (target input below it), or a count (hand, graveyard, creatures).');
def('string','String','value','Text: typed in, or the name of a target (target input below it). May be empty. Never gives a number.');
def('math2','Math','value','Math(A, B): combines two values into one. Can be nested.');
def('groupstat','Group stat','value','Reads a stat from every creature in a group and combines them into one value: greatest, lowest, total, average or count. An empty group gives 0.');
def('round','Round','value','Round(A): rounds a value to a whole number: up, down, or to the nearest.');

/* inputs of each node, in order: [kind, label]. kinds: eff (ability), tgt (target), type (Object type), num (number), str (text) */
const ARGS={summon:[['tgt','Zone'],['str','Name'],['num','Power'],['num','HP']],magicdmg:[['tgt','Target'],['num','Damage']],then:[['eff','First'],['eff','Then']],
  manual:[['type','Allowed']],auto:[['type','Allowed']],math2:[['num','A'],['num','B']],round:[['num','Value']]};
const argsOf=g=>g.id==='value'?(g.p.mode==='stat'?[['tgt','Of']]:[]):g.id==='string'?(g.p.mode==='name'?[['tgt','Of']]:[]):(ARGS[g.id]||[]);
const OPTIONAL=new Set(['type','tgt']); // a missing target is allowed: the ability just fails when it runs
const TGT=new Set(['manual','auto','tme','topp','copyt']);
const VAL=new Set(['value','string','math2','groupstat','round']);
const EXPR=new Set([...VAL,...TGT,'objtype']); // everything that is not an ability
/* does node id fit an input slot of kind want? (a String in a number slot "fits" so it can be reported as an error) */
const fits=(want,id)=>!G[id]?false:want==='eff'?G[id].c==='effect':want==='tgt'?TGT.has(id):want==='type'?id==='objtype':VAL.has(id);
const SIDE_T={any:'',enemy:'enemy ',mine:'my '};
const KIND_T={creature:'creature',player:'player',unit:'creature or player',empty:'empty zone',zone:'zone',any:'zone or player'};
const tlbl=p=>SIDE_T[p.side]+KIND_T[p.kind];

const defaults=id=>{const o={};(P[id]||[]).forEach(([k,,d])=>o[k]=d);return o;};
const I=(id,p={})=>({id,p:{...defaults(id),...p}});
const cloneG=gl=>JSON.parse(JSON.stringify(gl));
const VSRC={num:'',stat:'',hand:'hand size',gy:'graveyard size',mine:'my creatures',enemy:'enemy creatures'};
const VSTAT={hp:'HP',power:'Power',maxhp:'Max HP',shield:'Shield'};
const vlbl=p=>p.mode==='num'?String(p.num):p.mode==='stat'?VSTAT[p.stat]+' of':(VSRC[p.mode]||'(removed source)');
const RND={up:'up',down:'down',near:'to nearest'};
const OPS={add:'+',sub:'−',mul:'×',div:'÷',mod:'mod',pow:'^',log:'log',min:'min',max:'max'};
const GGRP={enemy:'enemy creatures',mine:'my creatures',all:'all creatures'};
const GAGG={max:'greatest',min:'lowest',sum:'total',avg:'average'};
const glbl=p=>p.agg==='count'?'count of '+GGRP[p.group]:GAGG[p.agg]+' '+VSTAT[p.stat]+' of '+GGRP[p.group];
const slbl=p=>p.mode==='text'?'"'+p.text+'"':p.mode==='name'?'name of':'(removed source)';
const lbl=g=>g.id==='objtype'?'Type: '+tlbl(g.p):g.id==='value'?'Value '+vlbl(g.p):g.id==='string'?'String '+slbl(g.p):g.id==='math2'?'Math '+OPS[g.p.op]:g.id==='groupstat'?'Group stat: '+glbl(g.p):g.id==='round'?'Round '+RND[g.p.mode]:G[g.id].n;
