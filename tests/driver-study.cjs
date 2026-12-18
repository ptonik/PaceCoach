// Test the offline facilitator page directly. No download or participant data.
const fs = require('node:fs'), path = require('node:path');
const assert = require('node:assert/strict');
const html = fs.readFileSync(path.join(__dirname, '../tools/driver-study.html'),'utf8');
const parts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)];
assert.equal(parts.length, 2);
new Function(parts[1][1]); // catch syntax mistakes in the DOM layer
const {allocate, csv, parse, block, pairs, lap} =
  new Function(parts[0][1]+';return {allocate,csv,parse,block,pairs,lap}')();
const roster = allocate(20,()=>0);
for (let size=20;size<=30;size+=2) {
  let i=0;
  const rows=allocate(size,()=>++i%2);
  assert.deepEqual(parse(csv(rows)),rows);
  assert.deepEqual(parse('\uFEFF'+csv(rows).replaceAll(',',';')),rows);
  for (let k=0;k<rows.length;k+=10) {
    assert.notEqual(rows[k].group,rows[k+5].group);
    assert.equal(rows[k].home,rows[k+5].home);
    assert.notEqual(rows[k].home,rows[k+3].track);
    if(k>0)assert.notEqual(rows[k-10].home,rows[k].home);
  }
}
assert.throws(()=>allocate(21));assert.throws(()=>parse(csv(roster).replace('D01','D11')));
assert.throws(()=>parse(csv(roster).replace('D02,P01,Solo','D02,P01,Auto')));
assert.equal(lap('1:02.345'),62345);assert.equal(lap('1:02,345'),62345);
assert.equal(lap('x'),'X');assert.equal(lap(''),null);
for(const value of ['=1+1','-10','1:70.000','1:23.4','bad','0'])assert.throws(()=>lap(value));
for(const [idx,time] of [[0,100000],[5,100000],[2,94000],[7,98000],[3,95000],[8,100000]]) {
  roster[idx].times = [time-1000,time,time+1000,'X','X'];
  roster[idx].control='Matched';
}
roster[2].times[3]=95000;
assert.equal(block(roster[2]).pace,94500);
assert.equal(block(roster[2]).rate,80);
const clean=parse(csv(roster));
assert.deepEqual(clean,roster);
let summary=pairs(clean);
assert(Math.abs(summary[1].pace-3.5)<.00001);
assert.equal(summary[1].rate,20);
assert.equal(summary[2].pace,5);
clean[2].times=Array(5).fill('X');
summary=pairs(clean);
assert.equal(summary[1].pace,null);assert.equal(summary[1].rate,-60);
clean[2].control='Mismatch';
assert.equal(pairs(clean)[1].rate,null);
clean[2].control='Matched';clean[2].times[4]=null;
assert.equal(pairs(clean)[1].rate,null);
console.log('Driver study passed for counterbalancing, CSV round-trips, parsing, missing blocks, clean-rate and paired outcomes.');
