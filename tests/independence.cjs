// Run with node tests/independence.cjs. Exercise the actual offline page logic.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const page = fs.readFileSync(path.join(__dirname, '../tools/replay.html'), 'utf8');
const env = { document: { getElementById: () => ({}) } };
vm.runInNewContext(page.split('<script>')[1].split('</script>')[0], env);
const progress = env.independenceProgress;
const lap = (ms, help = 'solo', quality = 'clean') => ({ ms, help, quality, valid: quality !== 'invalid' });
const solo = (...times) => times.map(ms => lap(ms));
const guided = (...times) => times.map(ms => lap(ms, 'guided'));

assert.equal(progress([]), null);
assert.equal(progress([{ valid: true }, lap(90000, 'unknown'), lap(91000, 'future')]), null);
const sparse = progress([...solo(99000, 101000), ...guided(92000, 98000, 93000)]);
assert.equal(sparse.pace, null);
assert.equal(sparse.spread, null);
assert.equal(sparse.previous, null);
assert.equal(sparse.guided, null, 'no conclusion after two Solo laps');
const five = progress([...solo(2000, 90000, 101000, 103000, 102000), ...guided(100000, 105000)]);
assert.equal(five.pace, 102000);
assert.equal(five.spread, 2000);
assert.equal(five.previousSpread, null);
assert.equal(five.previous, null, 'no overlapping three-lap windows');
assert.equal(five.guided, null, 'no conclusion after two Guided laps');

const laps = [
  ...guided(80000, 98000, 97000), ...solo(83000, 100000, 101000),
  lap(55000, 'light'), lap(54000, 'route'), lap(51000, 'memory'),
  lap(92000, 'solo', 'traffic'), lap(92000, 'solo', 'invalid'),
  lap(80000, 'solo', 'skip'), lap(10000, 'unknown'), { help: 'solo', ms: 50000, valid: true },
  ...solo(99000, 99500, 97000), ...guided(98500),
];
const snapshot = JSON.stringify(laps);
const summary = progress(laps);
assert.equal(JSON.stringify(laps), snapshot, 'preserve lap order for replay');
assert.equal(summary.items.length, laps.length);
assert.equal(summary.items[8].label, 'Memory');
assert.equal(summary.items[9].status, 'Traffic');
assert.equal(summary.items[10].status, 'Invalid');
assert.equal(summary.items[11].status, 'Skipped');
assert.equal(summary.items[13].status, 'Unrated');
assert.equal(summary.attempts, 7);
assert.equal(summary.cleanAttempts, 6);
assert.equal(summary.soloCount, 6);
assert.equal(summary.pace, 99000);
assert.equal(summary.spread, 2500);
assert.equal(summary.previousSpread, 18000);
assert.equal(summary.firstSolo, laps[3]);
assert.equal(progress(solo(90000, 90000, 90000)).spread, 0);
assert.equal(progress(solo(99000, 98000)).firstSolo, null);
assert.equal(progress(guided(98000, 97000)).firstSolo, null);
assert.equal(summary.previous.baseline, 100000);
assert.equal(summary.previous.ms, -1000);
assert.equal(summary.previous.change, 'faster');
assert.equal(summary.guided.baseline, 98000);
assert.equal(summary.guided.ms, 1000);
assert.equal(summary.guided.change, 'slower');

const invalid = lap(93000, 'solo', 'invalid');
const lastTen = progress([invalid, invalid, invalid, ...solo(95000, 96000, 97000),
  invalid, ...solo(96000, 98000, 97000, 98000, 95000, 96000),
  lap(78000, 'solo', 'traffic'), lap(72000, 'solo', 'skip'), lap(80000, 'memory')]);
assert.equal(lastTen.attempts, 10);
assert.equal(lastTen.cleanAttempts, 9);
assert.equal(progress([lap(99900, 'memory')]).attempts, 0);
assert.equal(progress([{ ...lap(99500), valid: false }]).cleanAttempts, 0);
assert.equal(progress([...solo(0, 109000, 98000), lap(NaN)]).pace, null);
for (const [ms, expected] of [[99899, 'faster'], [99900, 'steady'], [100000, 'steady'],
  [100100, 'steady'], [100101, 'slower']]) {
  const block = progress([...guided(98000, 100000, 103000),
    ...solo(97000, 102000, 100000, 96000, ms, 105000)]);
  assert.equal(block.previous.change, expected);
  assert.equal(block.guided.change, expected);
}
// A Solo lap can be silent all the way around. The crossing itself must
// clear the old prompt and stop its audio, even when no new call arrives.
const calls = [[59.9, 'brake'], [62, 'tip_apex'], [63, 'car_left'], [64, 'clear']];
const played = [];
let speaking = null;
const radio = env.replayRadio(calls, clip => { played.push(clip); speaking = clip; }, () => { speaking = null; });
const before = { help: 'guided', t0: 0 };
const first = { help: 'solo', t0: 60 };
const second = { help: 'solo', t0: 120 };
radio.update(before, .06, 59.95, false);
assert.equal(speaking, 'brake');
assert.equal(radio.call, calls[0]);
assert.equal(radio.update(first, 60.06, 60.06, false), true);
assert.equal(speaking, null);
assert.equal(radio.call, null, 'the caption cannot replay a stale cue');
radio.update(first, 60.06, 62.5, false);
assert.equal(speaking, null, 'solo ignores a reconstructed coach call');
radio.update(first, 60.06, 63.5, false);
assert.equal(speaking, 'car_left');
radio.update(first, 60.06, 64.5, false);
assert.equal(speaking, 'clear');
radio.update(second, 120.06, 120.06, false);
assert.equal(radio.call, null, 'spotter calls also expire at the next Solo lap');
assert.equal(speaking, null);
radio.update(first, 60.06, 63.5, true);
assert.equal(radio.call, calls[2], 'seeking restores a current spotter caption without speaking');
assert.equal(speaking, null);
radio.update(before, .06, 59.95, true);
assert.equal(radio.call, calls[0]);
radio.update(first, 60.06, 60.06, true);
assert.equal(radio.call, null, 'direct jump across modes');
radio.update(second, 120.06, 142, true);
assert.equal(radio.call, null);
assert.deepEqual(played, ['brake', 'car_left', 'clear']);
console.log('Driving solo passed for progress windows, spread, assistance modes, radio transitions and seeking.');
