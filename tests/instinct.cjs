// node tests/instinct.cjs
// Test the exact comparison and film drawing functions from the viewer.
// No game, browser or graphics packages required.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const html = fs.readFileSync(path.join(__dirname, '../tools/replay.html'), 'utf8');
const env = {document: { getElementById() { return {}; } }};
vm.runInNewContext(html.split('<script>')[1].split('</script>')[0], env);

function fixture() {
  const N=1000;
  const data = {
    lengthM: 1000, refName:'Teacher', teacherMs: 48000, mode:'real',
    track: [], laps:[{n:1,valid:true,help:'solo',quality:'clean',ms:49100}], frames:[],
    corners: [180,480,780].map((x,k)=>({from:x-40,to:x+40,pos:x/N,name:'T'+(k+1),dir:'left',sev:'medium'}))
  };
  for (let i=0;i<N;i++) {
    // At T1 the driver loses 0.4 seconds. At T2 it is 0.7 seconds.
    // Carrying the cumulative gap over to T3 would yield the wrong answer.
    const delta = Math.min(400, Math.max(0, i-140)*5) + Math.min(700,Math.max(0,i-440)*8.75);
    const t=i*48+delta;
    data.track.push(i,0);
    data.frames.push([t/1000,1,t,i,0,0,i,0,i>=440&&i<520?63:75,.2,0,75,.2,0,delta,[],i/N]);
  }
  return data;
}
const read = data => env.instinctQuestions(data);
const data=fixture();
const question=read(data)[0];
assert.equal(question.best.c.name,'T2');
assert.equal(question.best.loss,700);
assert.equal(question.best.clue.key,'apex');
assert.equal(question.best.clue.answer,'Slower at the apex');
assert.equal(question.choices.length,3);
assert.equal(question.best.clue.delta,-12);
assert(question.best.clue.observation.includes('12 km/h lower'));
for(const q of ['traffic', 'skip', 'invalid', undefined]) {
  const d=fixture();d.laps[0].quality=q;
  assert.equal(read(d).length,0);
}
for (const modify of [
  d=>d.laps[0].valid=false,
  d=>d.laps[0].help='unknown',
  d=>d.refName=null,
  d=>d.refName='Session best',
  d=>d.corners.length=1,
  d=>d.frames[470][14]=null,
  d=>d.frames.splice(470,4),
  d=>d.frames[465][16]=d.frames[464][16],
  d=>d.frames.forEach(f=>f[8]=75),                  // no measurable signal
  d=>d.frames.forEach(f=>f[14]*=.1),                 // marginal time gap
  d=>d.frames.forEach(f=>f[14]=f[14] >400 ? 400+(f[14]-400)*.6 : f[14]), // close call
]) {
  const d=fixture();modify(d);
  assert.equal(read(d).length,0,modify.toString());
}
const c=fixture();
c.frames.forEach((f,i)=>{
  f[10]=i>=392&&i<=445?.85:0;
  f[13]=i>=404&&i<=445?.85:0;
});
assert.equal(read(c)[0].best.clue.answer,'Earlier on the brake');
c.frames.forEach(f=>{f[10]=.7}); // the start of braking cannot be observed
assert.equal(read(c)[0].best.clue.key,'apex');
c.frames.forEach((f,i)=>{
  f[9]=i>=525?.7:0;
  f[12]=i>=495?.7:0;
});
assert.equal(read(c)[0].best.clue.answer,'Later on power');
c.laps.push({...c.laps[0],n:2});
c.frames.push(...c.frames.map(f=>[f[0]+50,2,...f.slice(2)]));
assert.equal(read(c).length,1,'avoid drilling the same turn again');
assert.equal(read(c)[0].lap.n,2,'most recent clear lap first');

// Exercise the perspective projection at both desktop and vertical sizes.
const labels=[];
const sink=new Proxy({canvas:{width:720,height:1280}},{
  get(obj,key){
    if(key in obj)return obj[key];
    return (...args)=>{
      for(const value of args)if(typeof value==='number')assert(Number.isFinite(value));
      if(key==='fillText')labels.push(args[0]);
      if(key==='createRadialGradient'||key==='createLinearGradient')return {addColorStop(){}};
    };
  }
});
env.chaseCamera(sink,640,420,data,data.frames[430]);
env.paintHighlight(sink,data,data.frames[481],data.laps[0],data.corners[1],.5,null);
assert(labels.includes('63')&&labels.some(label=>label.includes('T2')));
console.log('Blind reads passed for local splits, close calls, sparse data, clipped braking, clean comparisons and film drawing.');
