// Run with node tests/read_lap.cjs. Use the actual offline page script and
// leave its replay placeholder empty so no browser or audio device is needed.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const page = fs.readFileSync(path.join(__dirname, '../tools/replay.html'), 'utf8');
const env = { document: { getElementById: () => ({}) } };
vm.runInNewContext(page.split('<script>')[1].split('</script>')[0], env);
const questions = (data, flip = false) => env.readLapQuestions(data, () => flip ? 0 : .9);

function fixture(exit = 82) {
  const track = new Array(200);
  const corners = [{ name: 'T1', from: 30, pos: .5, to: 70 }];
  const laps = [1, 2].map(n => ({ n, valid: true, vs: 'teacher' }));
  const frames = [];
  for (const lap of laps) {
    for (let i = 0; i <= 42; i++) {
      const row = [];
      row[1] = lap.n;
      row[2] = 67 * i;
      row[8] = i < 21 ? (lap.n === 1 ? 99 : 90) : (lap.n === 1 ? 82 : exit);
      row[9] = i > 21 ? 0.75 : 0;
      row[10] = i < 21 ? 0.5 : 0;
      // Give the reference and the cumulative delta contradictory answers.
      row[11] = lap.n === 1 ? 250 : 45;
      row[14] = lap.n === 1 ? -2500 : 1500;
      row[16] = (29 + i) / 100;
      frames.push(row);
    }
  }
  return { track, corners, laps, frames };
}

const clear = questions(fixture(89));
assert.equal(clear.length, 1);
assert.equal(clear[0].correct, 'B');
assert.equal(clear[0].B.exit, 89);
assert.equal(clear[0].B.gas, 75);
assert.equal(clear[0].B.brake, 50);
assert.equal(questions(fixture(89), true)[0].correct, 'A', 'shuffling also swaps the answer');
assert.equal(questions(fixture(76))[0].correct, 'A');
assert.equal(questions(fixture(84))[0].correct, 'Even', 'inclusive 2 km/h tolerance');
assert.equal(questions(fixture(85)).length, 0, 'skip a marginal separation');

for (const [why, edit] of Object.entries({
  invalid: d => d.laps[1].valid = false,
  changedReference: d => d.laps[1].vs = 'limit lap',
  oneLap: d => d.laps.pop(),
  missingExit: d => d.frames.splice(-3),
  missingPedal: d => d.frames[31][9] = null,
  implausibleBrake: d => d.frames[30][10] = 2,
  missingFrames: d => d.frames.splice(15, 3),
  reversed: d => d.frames[15][16] = .41,
  wrapsTimingLine: d => d.corners[0].from = 95,
  unstableExit: d => d.frames[40][8] = 88,
  noUsefulClue: d => d.frames.forEach(f => { if (f[16] <= .5) f[8] = 90; }),
})) {
  const data = fixture(89);
  edit(data);
  assert.equal(questions(data).length, 0, why);
}
console.log('Read the lap passed for measured exits, ties, hidden reference data and unsuitable comparisons.');
