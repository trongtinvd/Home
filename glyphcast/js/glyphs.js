/* ---------- glyph data ---------- */
const G={};
const CATS=[['effect','Effects'],['mod','Modifiers'],['target','Targets'],['multi','Multicast'],['trigger','Triggers (the next effect becomes the payload)'],['passive','Passives'],['util','Utility'],['value','Values (inputs for the ability above them)']];
function def(id,n,c,d){G[id]={id,n,c,d};}
// params: [key, label, default]
const P={
  damage:[['dmg','Damage',3]], fireball:[['dmg','Damage',2],['splash','Splash',1]],
  sacrifice:[['dmg','Damage',3]], mend:[['heal','Heal',3]], ward:[['shield','Shield',2]],
  summon:[],
  manual:[],auto:[],
  objtype:[['side','Side','enemy','select',[['any','Any side'],['enemy','Enemy'],['mine','Mine']]],
           ['kind','Kind','creature','select',[['creature','Creature'],['player','Player'],['unit','Creature or player'],['empty','Empty zone'],['zone','Any zone'],['any','Anything (zone or player)']]]],
  magicdmg:[],
  value:[['mode','Source','num','select',[['num','Number'],['pick','Pick an object'],['target','The target'],['me','Me'],['opp','Opponent'],['hand','Cards in hand'],['gy','Cards in graveyard'],['mine','My creatures'],['enemy','Enemy creatures']]],
         ['stat','Stat','hp','select',[['hp','HP'],['power','Power'],['maxhp','Max HP'],['shield','Shield']],p=>['pick','target','me','opp'].includes(p.mode)],
         ['num','Number',3,'number',null,p=>p.mode==='num']],
  string:[['mode','Source','text','select',[['text','Typed text'],['pick','Name of a picked object'],['target','Name of the target']]],
          ['text','Text','Creature','text',null,p=>p.mode==='text']],
  groupstat:[['group','Group','enemy','select',[['enemy','Enemy creatures'],['mine','My creatures'],['all','All creatures']]],
             ['agg','Combine','max','select',[['max','Greatest'],['min','Lowest'],['sum','Total'],['avg','Average'],['count','Count']]],
             ['stat','Stat','power','select',[['power','Power'],['hp','HP'],['maxhp','Max HP'],['shield','Shield']],p=>p.agg!=='count']],
  round:[['mode','Round','up','select',[['up','Up'],['down','Down'],['near','To nearest']]]],
  math2:[['op','Operation','add','select',[['add','A + B'],['sub','A − B'],['mul','A × B'],['div','A ÷ B'],['mod','A mod B'],['pow','A ^ B (power)'],['log','log of A, base B'],['min','min(A, B)'],['max','max(A, B)']]]],
  meteor:[['dmg','Damage',5],['splash','Splash',2],['delay','Plays',1]], blackhole:[],
  heavy:[['bonus','+Value',2]], pierce:[],
  chain:[['repeats','Bounces',1],['pct','% value',50]], echo:[['times','Times',2]], fizzle:[['chance','% skip',25]],
  column:[],row:[],adjacent:[],random:[],self:[],
  multicast:[['count','Glyphs',2]],
  onhit:[],ondeath:[],timer:[['turns','Plays',2]],ondraw:[],
  lifelink:[['pct','% heal',100]],amplifier:[['bonus','+Value',1]],
  draw:[['count','Cards',1]],recall:[['count','Cards',1]],rebound:[]
};
def('damage','Damage','effect','Deal damage to a target.');
def('fireball','Fireball','effect','Damage the target and splash its neighbors.');
def('sacrifice','Sacrifice','effect','Deal damage. This card is destroyed (not sent to the graveyard).');
def('mend','Mend','effect','Heal a target.');
def('ward','Ward','effect','Give a target a shield.');
def('summon','Summon','effect','Create a creature on a zone of your side. Reads 3 inputs below it: String (name, may be empty), value (Power), value (HP). Power and HP are rounded down. With 0 or less HP it enters and dies at once.');
def('meteor','Meteor','effect','After some plays, hit a zone and splash its neighbors.');
def('blackhole','Black Hole','effect','Exile the target card from the board.');
def('heavy','Heavy','mod','Next effect gets added value.');
def('pierce','Pierce','mod','Next effect hits every card in the column. Can hit your own.');
def('chain','Chain','mod','Next effect bounces to random adjacent zones at a percent of its value.');
def('echo','Echo','mod','Next effect resolves several times.');
def('fizzle','Fizzle','mod','Chance to skip the next effect.');
def('column','Column','target','Next effect hits all cards in the chosen column on that side.');
def('row','Row','target','Next effect hits all cards in the chosen row.');
def('adjacent','Adjacent','target','Next effect also hits the 4 neighbors of the target.');
def('random','Random','target','Next effect picks a random target (enemy leaning).');
def('self','Self','target','Next effect targets you.');
def('multicast','Multicast','multi','Cast the next N glyphs together (they share modifiers).');
def('onhit','On Hit','trigger','Payload fires the next time any damage is dealt (at the spot hit).');
def('ondeath','On Death','trigger','Payload fires the next time any card dies (at that spot).');
def('timer','Timer','trigger','Payload fires at the end of the Nth Play after this one.');
def('ondraw','On Draw','trigger','Payload fires the next time you draw a card.');
def('lifelink','Lifelink','passive','Damage this card deals heals you for a percent of it.');
def('amplifier','Amplifier','passive','Glyphs to the right get added value.');
def('draw','Draw','util','Draw cards (copies of cards you have designed).');
def('recall','Recall','util','Return top graveyard cards to your hand.');
def('rebound','Rebound','util','This card returns to your hand instead of the graveyard.');

def('manual','Target','target','Next ability: you pick its target. Without an Object type below it, anything can be picked (any zone or player).');
def('auto','Auto target','target','Next ability: the target is picked at random from anything (any zone or player). An Object type below it limits what it can pick.');
def('objtype','Object type','target','What a Target / Auto target is allowed to pick: side + kind (creature, player, empty zone...).');
/* Premade abilities stay in the engine but are hidden from the palette. Only these are visible: */
def('magicdmg','Magic damage','effect','Deal damage to a target (anything, unless a Target node limits it; an empty zone means it fizzles). The amount comes from the Value node right after it and is rounded down.');
def('value','Value','value','A number: either typed in, or read from a game object (a creature, a player, hand or graveyard size).');
def('string','String','value','Text: typed in, or the name of a creature or player. May be empty. Never gives a number.');
def('math2','Math','value','Takes the next two values (A then B), combines them, and outputs one value. Can be nested.');
def('groupstat','Group stat','value','Reads a stat from every creature in a group and combines them into one value: greatest, lowest, total, average or count. An empty group gives 0.');
def('round','Round','value','Takes the next value and rounds it to a whole number: up, down, or to the nearest.');
const VISIBLE=['summon','magicdmg','manual','auto','objtype','value','string','math2','groupstat','round'];
/* inputs each ability reads from the nodes below it: [type, label, fallback] */
const ARGS={manual:[['type','Allowed',null]],auto:[['type','Allowed',null]],summon:[['str','Name','Creature'],['num','Power',1],['num','HP',1]],magicdmg:[['num','Damage',0]],math2:[['num','A',0],['num','B',0]],round:[['num','Value',0]]};
const EXPR=new Set(['value','string','math2','groupstat','round','objtype']);
/* does node id fit an input slot of kind want? ('type' slots take Object type; others take values) */
const fits=(want,id)=>want==='type'?id==='objtype':(EXPR.has(id)&&id!=='objtype');
const SIDE_T={any:'',enemy:'enemy ',mine:'my '};
const KIND_T={creature:'creature',player:'player',unit:'creature or player',empty:'empty zone',zone:'zone',any:'zone or player'};
const tlbl=p=>SIDE_T[p.side]+KIND_T[p.kind];
Object.values(G).forEach(g=>g.hidden=!VISIBLE.includes(g.id));

const defaults=id=>{const o={};(P[id]||[]).forEach(([k,,d])=>o[k]=d);return o;};
const I=(id,p={})=>({id,p:{...defaults(id),...p}});
const cloneG=gl=>JSON.parse(JSON.stringify(gl));
const VSRC={num:'',pick:'picked',target:'target',me:'my',opp:'opponent',hand:'hand size',gy:'graveyard size',mine:'my creatures',enemy:'enemy creatures'};
const VSTAT={hp:'HP',power:'Power',maxhp:'Max HP',shield:'Shield'};
const vlbl=p=>p.mode==='num'?String(p.num):['pick','target','me','opp'].includes(p.mode)?VSRC[p.mode]+' '+VSTAT[p.stat]:VSRC[p.mode];
const RND={up:'up',down:'down',near:'to nearest'};
const OPS={add:'+',sub:'−',mul:'×',div:'÷',mod:'mod',pow:'^',log:'log',min:'min',max:'max'};
const GGRP={enemy:'enemy creatures',mine:'my creatures',all:'all creatures'};
const GAGG={max:'greatest',min:'lowest',sum:'total',avg:'average'};
const glbl=p=>p.agg==='count'?'count of '+GGRP[p.group]:GAGG[p.agg]+' '+VSTAT[p.stat]+' of '+GGRP[p.group];
const slbl=p=>p.mode==='text'?'"'+p.text+'"':p.mode==='pick'?'picked name':'target name';
const elbl=e=>!e?'?':e.id==='value'?vlbl(e.p):e.id==='string'?slbl(e.p):e.id==='groupstat'?glbl(e.p):e.id==='round'?'round '+RND[e.p.mode]+'('+elbl((e.args||[])[0])+')':'('+elbl((e.args||[])[0])+' '+OPS[e.p.op]+' '+elbl((e.args||[])[1])+')';
const lbl=g=>g.id==='objtype'?'Type: '+tlbl(g.p):g.id==='value'?'Value '+vlbl(g.p):g.id==='string'?'String '+slbl(g.p):g.id==='math2'?'Math '+OPS[g.p.op]:g.id==='groupstat'?'Group stat: '+glbl(g.p):g.id==='round'?'Round '+RND[g.p.mode]:G[g.id].n+((P[g.id]||[]).length?' '+P[g.id].map(([k])=>g.p[k]).join('/'):'');

