// node tests/pit_chat.cjs — real viewer analysis with simulated DOM and
// speech interfaces. Never request actual microphone access in CI.
const fs = require('node:fs'), path = require('node:path');
const vm = require('node:vm'), assert = require('node:assert/strict');
const read = f => fs.readFileSync(path.join(__dirname,'..','tools',f),'utf8');
const src = read('pit_chat.js');
const replay = read('replay.html').split('<script>')[1].split('</script>')[0];
assert.doesNotMatch(src,/\b(fetch|XMLHttpRequest|sendBeacon|WebSocket|innerHTML|install|getUserMedia)\b|<\/script>/);
class Node {
  constructor(tagName) {
    this.tagName=tagName; this.kids=[]; this.events={}; this.hidden=false; this.open=false;
  }
  append(...kids){for (const k of kids) {this.kids.push(k); k.parentElement=this;}}
  insertBefore(child,ref){assert.equal(ref.parentElement,this);this.kids.splice(this.kids.indexOf(ref),0,child);}
  setAttribute(k,v){this[k]=v;}
  addEventListener(name,fn){(this.events[name]??=[]).push(fn);}
  dispatchEvent(event){for (const fn of this.events[event.type]||[]) fn(event);}
  click(){this.dispatchEvent({type:'click'});}
  scrollIntoView(){}
  find(p) { if(p(this)) return this; for (const x of this.kids) { const result=x.find(p); if (result) return result; } }
}
function fixture() {
  const track=Array(200).fill(0);
  const corners=[{name:'T1',from:15,to:35,pos:.25},{name:'Eau Rouge',from:55,to:80,pos:.7}];
  const laps=[],frames=[];
  for(const [i,ms] of [61000,60000,62000,59000,58000,59500].entries()){
    const n=i+1;
    laps.push({n,ms,valid:true,help:'solo',quality:'clean'});
    for(let j=0;j<=1000;j++){
      const p=j/1000, f=Array(17).fill(0);
      f[1]=n;f[2]=ms*p;f[16]=p;f[8]=80+20*p+i;
      f[9]=i<3?.2:.8;
      f[10]=p<.25 || (p>=(i<3?.60:.64) && p<.7) ? .8 : 0;
      frames.push(f);
    }
  }
  laps.push({n:7,ms:20000,help:'solo',quality:'traffic',valid:true});
  return {track,corners,laps,frames,lengthM:1000,mode:'real'};
}
function mount({data=fixture(), pack='available', framed=false, local=true, old=false}={}) {
  const doc = new Node('document'), win = new Node('window'), nodes={};
  const get=id=>nodes[id]??=new Node(id);
  doc.getElementById=get;doc.createElement=tag=>new Node(tag);
  get('reviewBody').append(get('debrief'),get('challenge'));
  const api={document:doc,window:win,$:get,Event,lapTime:ms=>(ms/1000).toFixed(3),
    setPlaying(){},pauseComparison(){}};
  win.top=framed?{}:win;win.isSecureContext=true;
  const spoken=[],records=[],checks=[];
  win.speechSynthesis={speak(s){spoken.push(s);},cancel(){},getVoices:()=>[
    {lang:'en-US',voiceURI:'remote',localService:false},
    {lang:'en-GB',voiceURI:'english',localService:local}
  ]};
  win.SpeechSynthesisUtterance=class {constructor(text){this.text=text;}};
  win.SpeechRecognition=class {
    static async available(options){checks.push(options);return pack;}
    start(){assert.equal(this.processLocally,true);records.push(this);}
    abort(){this.aborted=true;}
  };
  if(!old) win.SpeechRecognition.prototype.processLocally=false;
  vm.createContext(api);
  vm.runInContext(replay,api);
  api.data=data;
  vm.runInContext('(function(R){const highlightPair=sessionDebrief(R).pick;\n'+src+'\n})(data)',api);
  const chat=get('reviewBody').kids[1];
  assert.equal(chat.id,'pitChat');
  assert.equal(chat.open,false);
  const tag=name=>chat.find(n=>n.tagName===name);
  const btn=t=>chat.find(n=>n.tagName==='button'&& n.textContent===t);
  const text=()=>chat.find(n=>n.className==='prompt').kids.map(c=>c.textContent).join(' ');
  const ask=value=>{tag('input').value=value;tag('form').dispatchEvent({type:'submit',preventDefault(){}});return text();};
  chat.open=true; chat.dispatchEvent({type:'toggle'});
  return {get,btn,ask,text,chat,spoken,records,checks};
}
const tick=()=>new Promise(resolve=>setImmediate(resolve));
(async()=>{
  const a=mount();
  a.get('reviewBody').hidden=true;
  assert.equal(a.ask('Where did I lose?').trim(),'');
  a.get('reviewBody').hidden=false;
  assert.match(a.ask('what changed at t1?'),/T1.*L1 → L4.*0\.570 s faster/);
  assert.match(a.ask('brakes?'),/can’t see both brake onsets/);
  assert.match(a.ask('Braking at Eau Rouge'),/Eau Rouge.*40 m later/);
  assert.match(a.ask('exit speed'),/Eau Rouge.*20% to 80%/);
  assert.match(a.ask('turn two'),/Eau Rouge/);
  assert.match(a.ask('Next drill'),/Eau Rouge.*3 clean laps/);
  a.btn('Show both passes').click();
  assert.equal(a.get('segment').value,'1');
  assert.match(a.ask('Solo pace'),/59\.000.*2\.000 s faster.*6 of the last 6/);
  assert.match(a.ask('fastest lap'),/Lap 5 .*58\.000/);
  assert.match(a.ask('T73'),/No such turn/);
  assert.match(a.ask('Where did I lose?'),/No clear setback/);
  assert.match(a.ask('snow forecast'),/Ask about this session/);
  const track=fixture();
  track.corners[1].nickname='Sławińskiego';
  track.corners[1].name='T2 · Sławińskiego';
  assert.match(mount({data:track}).ask('braking at slawinskiego'),/Sławińskiego/);
  track.corners[0].nickname='Sławińskiego';
  assert.match(mount({data:track}).ask('slawinskiego'),/Which turn/);
  const older=fixture();for(const lap of older.laps){lap.help='unknown';lap.quality='skip';}
  assert.match(mount({data:older}).ask('T1'),/Missing comparison/);
  await tick();
  assert.equal(a.checks.length,1);assert.equal(a.checks[0].processLocally,true);
  assert.equal(a.spoken.length+a.records.length,0);
  a.btn('Ask by voice').click();
  a.records[0].onresult({results:[[{transcript:'exit at turn two'}]]});
  assert.match(a.text(),/Eau Rouge.*20% to 80%/);
  assert(a.records[0].aborted);
  a.btn('Read aloud').click();assert.equal(a.spoken[0].voice.voiceURI,'english');
  a.btn('Ask by voice').click();
  a.get('begin').click();assert(a.records[1].aborted);
  a.get('exercise').open=true;
  const frozen=a.text();
  a.records[1].onresult({results:[[{transcript:'solo'}]]});a.ask('solo');
  assert.equal(a.text(),frozen);
  for (const options of [{framed:true},{pack:'downloadable'},{pack:'unavailable'},{old:true}]) {
    const b=mount({...options,local:false});
    await tick();b.ask('T1');
    assert(b.btn('Ask by voice').hidden&&b.btn('Read aloud').hidden);
    b.btn('Ask by voice').click();b.btn('Read aloud').click();
    assert.equal(b.spoken.length+b.records.length,0);
  }
  console.log('Pit chat passed for route aliases, follow-ups, mixed quality, clipped traces, quiz gating and local-only speech controls.');
})().catch(err=>{console.error(err);process.exitCode=1;});
