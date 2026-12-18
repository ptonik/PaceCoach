// node tests/debrief.cjs — use the same functions as the offline viewer.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const page = fs.readFileSync(path.join(__dirname, '../tools/replay.html'), 'utf8');
const env = { document: { getElementById: () => ({}) } };
vm.runInNewContext(page.split('<script>')[1].split('</script>')[0], env);
const { sessionDebrief, comparePasses, debriefCopy, independenceProgress } = env;

function session(times, modes = []) {
  const track = [], corners = [{ from: 30, to: 70, pos: .5, name: 'T1', sev: 'tight', dir: 'right' }];
  const laps = [], frames = [];
  for (let i = 0; i < 100; i++) track.push(i, i);
  times.forEach((ms, index) => {
    const n = index + 1;
    laps.push({ n, ms, valid: true, help: modes[index] || 'solo', quality: 'clean' });
    for (let i = 0; i <= 1000; i++) {
      const row = [];
      row[1] = n; row[2] = ms * i / 1000; row[16] = i / 1000;
      row[3] = i; row[4] = i; row[5] = .25;
      row[8] = 3600000 / ms;
      row[9] = i > 500 ? .9 : 0; row[10] = i < 500 ? .8 : 0;
      // The reference and lap delta must never determine the answer.
      row[11] = 2 * ms; row[14] = -ms;
      frames.push(row);
    }
  });
  return { track, corners, laps, frames, lengthM: 1000, mode: 'real' };
}
const times = [61000, 60000, 62000, 59000, 58000, 59500];
const s = session(times);
const review = sessionDebrief(s);
assert.equal(review.delta, -2000);
assert.equal(review.pick.repeated, true);
assert.equal(review.pick.before.lap.n, 1);
assert.equal(review.pick.after.lap.n, 4);
assert(Math.abs(review.pick.ms + 970) < .001);
assert.equal(debriefCopy(review, review.pick, String).headline, '2.000 s faster');
for (const fraction of [0, .1, .5, .99, 1]) {
  const p = comparePasses(review.pick, fraction);
  assert(Math.abs(p.a[16] - p.b[16]) < 1e-8);
  assert(Math.abs(p.delta - review.pick.ms * fraction) < .001);
  assert(Math.abs(p.ghost[2] - review.pick.before.t0 - p.elapsed) < .001);
}
const worse = sessionDebrief(session(times.slice().reverse()));
assert.equal(debriefCopy(worse, worse.pick, String).headline, '2.000 s slower');
assert.equal(comparePasses(worse.pick, 1).ghost, null);
const flat = sessionDebrief(session([60000, 60000, 60000, 60060, 60060, 60060]));
assert(flat.steady && !flat.pick.repeated);
assert.equal(debriefCopy(flat, flat.pick, String).headline, 'Steady pace');
const outlier = sessionDebrief(session([60000, 60000, 60000, 59000, 59100, 61000]));
assert.equal(outlier.pick.repeated, false, 'the third later pass went backwards');
const demo = session([...times, ...Array(6).fill(59000)], Array(6).fill('adaptive'));
const earlier = sessionDebrief(demo);
assert.equal(earlier.label, 'Solo');
assert.equal(earlier.delta, 0);
assert.equal(earlier.pick.label, 'Adaptive');
assert.equal(earlier.pick.history, true);
assert.equal(independenceProgress(demo.laps).soloCount, 6);
assert(debriefCopy(earlier, earlier.pick, String).evidence.includes('Earlier Adaptive'));
assert.equal(sessionDebrief(session([60000])).pairs.length, 0);
const legacy = session([70000, 62000], ['unknown', 'unknown']);
legacy.laps.forEach(l => { delete l.quality; });
assert.equal(sessionDebrief(legacy).blocks, false);
assert.equal(sessionDebrief(legacy).pick.repeated, false);
for (const quality of ['traffic', 'skip', 'invalid']) {
  const blocked = session([61000, 60000]);
  blocked.laps[1].quality = quality;
  assert.equal(sessionDebrief(blocked).pairs.length, 0);
}
const invalid = session(times);
invalid.laps.forEach(l => { l.valid = false; });
assert.equal(sessionDebrief(invalid).best, null);
const damaged = session(times);
damaged.frames.splice(420, 10);
assert.equal(sessionDebrief(damaged).pairs.length, 0);
assert.equal(sessionDebrief(session([61000, 60000], ['solo', 'guided'])).pairs.length, 0);
console.log('Debrief passed for trend, stability, setbacks, modes, adverse data, aligned replay and equal-time ghost.');
