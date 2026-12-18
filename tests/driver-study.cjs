// Local study checks. No participant data, network requests or real downloads.
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const assert=require('node:assert/strict');
const html=fs.readFileSync(path.join(__dirname,'../tools/driver-study.html'),'utf8');
const parts=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)];
assert.equal(parts.length,2);
const {allocate,csv,parse,block,pairs,lap,summaries,comparisonCSV}=
  new Function(parts[0][1]+';return {allocate,csv,parse,block,pairs,lap,summaries,comparisonCSV}')();
const close=(a,b)=>assert(Number.isFinite(a)&&Math.abs(a-b)<1e-8,a+' vs '+b);
const orders=new Set();
for(const size of [21,24,27,30]){
  for(let seed=0;seed<6;seed++){
    const rows=allocate(size,n=>n===2?seed%2:seed%3);
    assert.deepEqual(parse(csv(rows)),rows);
    assert.deepEqual(parse('\uFEFF'+csv(rows).replaceAll(',',';')),rows);
    assert.equal(pairs(rows).length,size*5);
    for(let i=0;i<rows.length;i+=18){
      const ids=[0,6,12].map(j=>rows[i+j]);
      assert.deepEqual(ids.map(r=>r.group).sort(),['Auto','Guided','Solo']);
      orders.add(ids.map(r=>r.group).join(''));
      assert(ids.every(r=>r.home===rows[i].home));
      assert.notEqual(rows[i].home,rows[i+4].track);
      if(i)assert.notEqual(rows[i-18].home,rows[i].home);
    }
  }
}
assert.equal(orders.size,6);
for(const n of [20,22,32,12])assert.throws(()=>allocate(n,()=>0));
assert.equal(lap('1:02.345'),62345);assert.equal(lap('1:02,345'),62345);
assert.equal(lap('x'),'X');assert.equal(lap(''),null);
for(const v of ['=1+1','-10','1:70.000','1:23.4','bad','0'])assert.throws(()=>lap(v));

const rows=allocate(24,n=>n-1);
const time=(i,pace,clean=4,modes='')=>Object.assign(rows[i],{
  control:'Matched',times:Array.from({length:5},(_,k)=>k<clean?pace:'X'),modes});
for(const j of [0,6,12])time(j,100000);
time(1,90000,4,'ALRSS');time(7,80000,5,'GGGGG');time(13,100000,3,'SSSSS');
time(2,90900);time(8,84000,3);time(14,100000,3);
time(3,94000);time(9,98000,3);time(15,100000);
time(4,95000);time(10,100000);time(16,110000);
time(5,96500,3);time(11,99000);time(17,100000);
rows[3].times=[93000,94000,95000,95000,'X'];
assert.deepEqual(block(rows[3]),{pace:94500,rate:80});
assert.deepEqual(parse(csv(rows)),rows);
const focus=(phase,left='Auto',right='Guided')=>pairs(rows).find(r=>r.phase===phase&&r.left===left&&r.right===right);
close(focus('Return').pace,3.5);close(focus('Return').rate,20);
close(focus('Withdrawal').pace,4);close(focus('Withdrawal').rate,40);
close(focus('Transfer').pace,5);close(focus('Transfer').rate,0);
close(focus('Immediate').pace,-6.9);close(focus('Week').pace,2.5);
close(focus('Return','Auto','Solo').pace,5.5);
close(focus('Return','Guided','Solo').pace,2);
const costs=summaries(rows);
close(costs[1].withdrawal.pace,5);close(costs[1].withdrawal.rate,40);
assert.equal(costs[0].modes,'ALRSS');
const comparisons=comparisonCSV(rows);
assert(comparisons.includes('Auto,Guided,Withdrawal,4.0000,pp,40'));
assert(!comparisons.includes('NaN'));
for(const [a,b] of [['D01','D11'],['D02,T01,Guided','D02,T01,Auto'],['ALRSS','?LRSS'],
    ['ALRSS','=1+1'],['GGGGG','GGGGS'],['SSSSS','GGGGG'],['Matched','Broken'],['Immediate','Week']])
  assert.throws(()=>parse(csv(rows).replace(a,b)));
rows[7].control='Mismatch';rows[7].modes='G?GGS';
assert.deepEqual(parse(csv(rows)),rows);
assert.equal(focus('Withdrawal').rate,null);
close(focus('Return').pace,3.5); // intent to treat, keep eligible later blocks
rows[3].times=Array(5).fill('X');
assert.equal(focus('Return').pace,null);close(focus('Return').rate,-60);
rows[3].times[0]=null;
assert.equal(focus('Return').rate,null);
close(focus('Return','Guided','Solo').pace,2); // missing third driver does not erase the pair

// Prior two-arm studies keep the exact roster, schema, stages and result.
const old=['driver,pair,group,home,phase,track,control,lap1,lap2,lap3,lap4,lap5'];
for(let i=0;i<20;i++){
  const num=n=>String(n).padStart(2,'0'),pair=Math.floor(i/2),home=pair%2?'A':'B';
  for(const phase of ['Baseline','Immediate','Return','Transfer','Week']){
    const t=phase==='Return'?(i%2?100000:95000):100000;
    old.push(['D'+num(i+1),'P'+num(pair+1),i%2?'Solo':'Auto',home,phase,
      phase==='Transfer'?(home==='A'?'B':'A'):home,'Matched',t,t,t,'X','X'].join(','));
  }
}
const prior=old.join('\r\n')+'\r\n';
assert.equal(csv(parse(prior)),prior);assert.equal(pairs(parse(prior)).length,40);
close(pairs(parse(prior))[1].pace,5);
assert.throws(()=>parse(prior.replace('D02,P01,Solo','D02,P01,Auto')));

// Exercise roster, concealment, navigation, validation and exports through the actual handlers.
const el=()=>({value:'',children:[],dataset:{},setAttribute(){},add(v){this.children.push(v);},
  append(v){this.children.push(v);},replaceChildren(){this.children=[];},click(){this.clicked=true;}});
const dom=Object.fromEntries([...html.matchAll(/ id="(\w+)"/g)].map(m=>[m[1],el()]));
const downloads=[];
const ctx=vm.createContext({document:{getElementById:id=>dom[id],createElement:el},
  window:{addEventListener(){}},Option:function(t,v){this.value=v;},confirm:()=>true,
  crypto:{getRandomValues:b=>{b[0]=0;return b;}},Blob,URL:{createObjectURL:blob=>downloads.push(blob),revokeObjectURL(){}},setTimeout(){}});
vm.runInContext(parts.map(p=>p[1]).join('\n'),ctx);
dom.size.value='21';dom.new.onclick();
assert.equal(dom.driver.children.length,21);assert(dom.arm.disabled);
dom.arm.onclick();assert(!dom.arm.textContent.includes('practice'));
for(const field of dom.attempts.children)field.children[0].value='1:32.000';
dom.control.value='Matched';dom.record.onclick();dom.arm.onclick();
assert.equal(dom.arm.textContent,'D01 · Guided practice');
dom.phase.value='Practice';dom.phase.onchange();assert.equal(dom.modeBox.hidden,false);
for(const field of dom.attempts.children)field.children[0].value='X';
dom.control.value='Matched';dom.codes.value='ggggs';dom.record.onclick();
assert.match(dom.out.textContent,/differ/);
dom.codes.value='ggggg';dom.record.onclick();
assert.match(dom.out.textContent,/0% clean/);
dom.contrast.value='2';dom.contrast.onchange();assert.match(dom.direction.textContent,/Guided over Solo/);
dom.save.onclick();dom.paired.onclick();assert.equal(downloads.length,2);
vm.runInContext('load(parse('+JSON.stringify(prior)+'))',ctx);
assert(dom.costs.hidden&&dom.contrastBox.hidden);assert.equal(dom.results.children.length,4);
assert.equal(dom.phase.children.length,5);
console.log('Driver pilot passed for three-arm allocation, prior paired studies, matched withdrawal, retention, transfer, missing data, CSV safety and facilitator controls.');
