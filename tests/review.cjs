// node tests/review.cjs [path/to/Review No Notes.html]
// A regular Lua recorder produces the input. All review steps run in JS.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');
const root = path.join(__dirname, '..');
const read = p => fs.readFileSync(path.join(root, p), 'utf8');
const b64 = text => Buffer.from(text).toString('base64');
const version = read('manifest.ini').match(/^VERSION = ([\d.]+)/m)[1];
const shell = process.argv[2] ? fs.readFileSync(process.argv[2], 'utf8')
  : read('tools/review.html').replace('/*READER*/', () => read('tools/session_reader.js'))
    .replace("/*PLAYER*/''", JSON.stringify(b64(read('tools/replay.html'))))
    .replace("/*VERSION*/''", JSON.stringify(version));
const [session, combo, turns] = execFileSync('luajit', ['-e', `
  package.path = './tests/?.lua;' .. package.path
  local app, s = require('story').run{ laps = 4, windows = false }
  local key = 'C:/Users/me/Documents/Assetto Corsa/PaceCoach/ks_synthetic-rect__test_car'
  local text, combo = s.store[key .. '.session.txt'], s.store[key .. '.txt']
  local real = assert(dofile('tools/real_laps.lua').load(text, combo))
  local turns = {}
  for _, c in ipairs(real.world.corners) do
    turns[#turns+1] = table.concat({c.dir, c.severity, c.startCell-1, c.apexCell-1, c.endCell-1}, ',')
  end
  print(text .. '@@@' .. combo .. '@@@' .. table.concat(turns, '|'))
`], { cwd: root, encoding: 'utf8' }).split('@@@');

function launch(preload) {
  const elements = {};
  const document = { body: { dataset: {} }, addEventListener() {},
    getElementById(id) { return elements[id] ||= { focus() {}, removeAttribute(k) { delete this[k]; } }; } };
  const page = preload ? shell.replace('/*PRELOAD*/null', JSON.stringify(preload.map(b64))) : shell;
  const env = { document, TextDecoder, TextEncoder, atob };
  vm.runInNewContext(page.split('<script>')[1].split('</script>')[0], env);
  return { env, elements };
}
const {env, elements} = launch([session, combo]);
const {readSession} = env;
const loaded = () => JSON.parse(elements.viewer.srcdoc.match(/const R = (.*);/)[1]);
const R = loaded();
assert.match(shell, /<title>No Notes · Review a session<\/title>/);
assert.match(elements.viewer.srcdoc, /<title>No Notes · Session replay<\/title>/);
assert.match(session, /^PACECOACH 1\n/);  // Native files stay readable across the rename.
assert.equal(R.version, version);
assert.equal(R.telemetryOnly, true);
assert.equal(R.laps.length, 4);
assert.equal(R.refName, 'Teacher');
assert.equal(R.says.length + R.calls.length, 0);
assert.equal(R.corners.map(c => [c.dir, c.sev, c.from, Math.round(c.pos * R.track.length / 2), c.to].join(',')).join('|'),
  turns.trim(), 'turn detection must agree with the Lua reader');
// The replay derives its numbering from the driven path. An anchor two
// cells away can retain its nickname without assuming the same corner list.
assert(R.corners.every((c, i) => c.name === 'T'+(i+1) && c.tag === c.name && !c.nickname));
const n = R.track.length / 2, turn = R.corners[1], anchor = Math.round(turn.pos * n) + 1;
const sign = turn.dir === 'left' ? 'L' : 'R';
const named = (...lines) => session.replace('[lap ', () => lines.join('\n') + '\n[lap ');
const label = (name, cell = anchor + 2) => 'name.' + cell + '=' + sign + '|' + name;
const namedText = named(label('Duża Patelnia'));
const recovered = readSession(namedText, combo).replay.corners[1];
assert.equal(recovered.nickname, 'Duża Patelnia');
assert.equal(recovered.name, 'T2 · Duża Patelnia');
assert.equal(recovered.tag, 'T2');
assert.equal(readSession(named(label('Ä'.repeat(40))), combo).replay.corners[1].nickname, 'Ä'.repeat(40));
assert.equal(readSession(named(label('Alpha'), label('Beta', anchor)), combo).replay.corners[1].name, 'T2');
assert.equal(readSession(named(label('Alpha'), label('Beta')), combo).replay.corners[1].name, 'T2');
for (const value of ['Turn 5', 'Zakręt 12', 'Sector 3B', 'Unknown', '</script>', 'x|y', 'x#y', 'x%y', 'x\\y', 'x\ty', '\u202Eflip', 'Ä'.repeat(41), ' ']) {
  assert(!env.readPaceFile(named(label(value))).labels.length, 'unsafe optional label accepted');
}
const marker = '/*AUDIO*/null';
const marked = launch([named(label(marker)), combo]);
assert.equal(JSON.parse(marked.elements.viewer.srcdoc.match(/const R = (.*);/)[1]).corners[1].nickname, marker);
const apply = (positions, cell, dir='left') => {
  const turns = positions.map(pos => ({pos,dir:'left'}));
  env.labelTurns(turns, [{cell,dir,label:'Kurve'}], 1000, 1000);
  return turns.map(c => c.name);
};
assert.deepEqual(apply([.01, .09], 50), ['T1','T2'], 'ambiguous midpoint');
assert.deepEqual(apply([.01], 965), ['T1 · Kurve'], 'wrap over timing line');
assert.deepEqual(apply([.01], 964), ['T1'], 'outside 45 m');
assert.deepEqual(apply([.01], 10, 'right'), ['T1'], 'opposite direction');

let previous;
for (const f of R.frames) {
  assert.equal(f.length, 17);
  assert(f[16] >= 0 && f[16] < 1);
  assert(Math.abs(f[0] - R.laps[f[1]-1].t0 - f[2]/1000) <= .00051);
  if (previous) assert(previous[0] < f[0], 'continuous clock');
  previous = f;
}

const solo = readSession(session).replay;
assert.equal(solo.refName, 'Session best');
assert.equal(solo.teacherMs, Math.min(...R.laps.map(l => l.ms)));
const pb = solo.laps.find(l => l.ms === solo.teacherMs);
assert(solo.frames.filter(f => f[1] === pb.n).every(f => !f[14] && f[8] === f[11]), 'align by position');
for (const wrong of [combo.replace('car=test_car', 'car=other'), combo.replace('track=ks_', 'track=other'),
  combo.replace('[lap teacher]', '[lap teacher]\nvalid=0'), 'broken']) {
  const result = readSession(session, wrong);
  assert(result.warning && result.replay.refName === 'Session best');
}
const invalid = readSession(session.replaceAll('quality=clean', 'quality=invalid')).replay;
assert(invalid.laps.every(l => !l.valid) && !invalid.refName && invalid.frames.every(f => f[14] === null));
assert.equal(readSession(session.replace('help=guided', 'help=adaptive')).replay.laps[0].help, 'adaptive');
const legacy = session.replace(/^(help|quality)=.*\n/gm, '');
assert(readSession(legacy).replay.laps.every(l => l.help === 'unknown' && l.quality === 'skip'));
const mixed = readSession(session.replace('help=guided', 'help=solo').replace('quality=clean', 'valid=0\nquality=traffic'));
assert(mixed.replay.laps[0].help === 'solo' && mixed.replay.laps[0].quality === 'traffic' && !mixed.replay.laps[0].valid);
assert.throws(() => readSession(session.replace('n=1000', 'n=90000000')));
assert.throws(() => readSession(session.replace(/\nv=\d+/, '\nv=Infinity')));
assert.throws(() => readSession(session.slice(0, -100)));
assert.throws(() => readSession(combo));
const malicious = '</script><img src=x onerror=alert(1)>';
const hostile = launch([session.replace('car=test_car', 'car=' + malicious)]);
assert(hostile.elements.session.textContent.includes(malicious));
const hostileName = launch([named(label(malicious)), combo]);
assert(!hostileName.elements.viewer.srcdoc.includes(malicious), 'unsafe turn name leaked into viewer markup');
assert(!hostile.elements.viewer.srcdoc.includes(malicious), 'raw metadata leaked into viewer markup');

(async () => {
  elements.another.onclick();
  assert(elements.viewer.hidden && !elements.viewer.srcdoc);
  const input = { name: 'local.session.txt', text: async () => session, size: session.length };
  await env.openFiles([input, input]);
  assert(!elements.message.hidden);
  await env.openFiles([input]);
  assert(!elements.viewer.hidden && loaded().refName === 'Session best');
  await env.openFiles([{ name: 'local.txt', text: async () => combo }, input]);
  assert.equal(loaded().refName, 'Teacher');
  console.log('Offline review passed for auto-open, file selection, Lua turn parity, timing, metadata, ghosts and damaged files.');
})().catch(error => { console.error(error); process.exitCode = 1; });
