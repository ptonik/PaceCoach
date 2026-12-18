// Offline browser reader for the PACECOACH 1 format. No game, Lua runtime,
// generated cues or network access. The viewer uses the same frame layout
// as tools/make_replay.lua. See tests/review.cjs for cross-checks with Lua.
'use strict';
const maxFileSize = 12 * 1024 * 1024;
const scales = { t: 1, v: 10, gas: 100, brake: 100, steer: 10, gear: 1, x: 100, z: 100 };
const modes = new Set(['guided', 'light', 'route', 'solo', 'memory', 'adaptive']);
const qualities = new Set(['clean', 'traffic', 'invalid', 'skip']);

function readPaceFile(text, combo = false) {
  function check(ok, message = 'This recording is incomplete or damaged.') {
    if (!ok) throw new Error(message);
  }
  check(typeof text === 'string' && text.length <= maxFileSize, 'Choose a PaceCoach file up to 12 MB.');
  const lines = text.replace(/^\uFEFF/, '').split(/\r?\n/, 1000);
  check(lines.length < 1000 && lines.shift() === 'PACECOACH 1', 'Choose a PaceCoach session file.');
  const header = Object.create(null), sections = new Map();
  let current = header;
  for (const line of lines) {
    if (!line) continue;
    const match = line.match(/^\[lap (\w+)\]$/);
    if (match) {
      check(!sections.has(match[1]) && sections.size < 32);
      current = Object.create(null);
      sections.set(match[1], current);
    } else {
      const i = line.indexOf('='), key = line.slice(0, i);
      // A repeated optional name is ambiguous. Drop both labels without
      // sacrificing the recording. Duplicate timing/data fields still fail.
      if (current === header && key.startsWith('name.') && Object.hasOwn(header, key)) {
        header[key] = null;
        continue;
      }
      check(i > 0 && !Object.hasOwn(current, key));
      current[key] = line.slice(i + 1);
    }
  }
  const n = Number(header.n);
  check(Number.isInteger(n) && n >= 16 && n <= 6000);
  check(header.car && header.track && header.car.length <= 256 && header.track.length <= 256);
  const names = [...sections.keys()].filter(k => combo ? k === 'teacher' : /^lap\d+$/.test(k));
  check(names.length, combo ? 'No saved teacher lap.' : 'No complete laps in this session.');
  names.sort((a, b) => Number(a.slice(3)) - Number(b.slice(3)));
  const laps = names.map(name => {
    const raw = sections.get(name);
    const ms = Number(raw.timeMs);
    check(Number.isInteger(ms) && ms > 0 && ms <= 3600000, 'Lap time outside the replay range.');
    const valid = (!Object.hasOwn(raw, 'valid') || raw.valid === '1') && raw.quality !== 'invalid';
    const help = modes.has(raw.help) ? raw.help : 'unknown';
    let quality = qualities.has(raw.quality) ? raw.quality : 'skip';
    if (!valid && quality === 'clean') quality = 'invalid';
    const lap = { ms, valid, help, quality };
    for (const [channel, scale] of Object.entries(scales)) {
      const values = raw[channel]?.split(',', n + 1);
      check(values?.length === n);
      lap[channel] = values.map(value => {
        check(/^-?\d{1,10}$/.test(value));
        return Number(value) / scale;
      });
    }
    // The recorder can patch the first cell with the final timestamp.
    // The timing line itself is always zero in this lap's clock.
    lap.t[0] = 0;
    for (let i = 0; i < n; i++) {
      check(lap.t[i] >= 0 && lap.t[i] <= ms + 100 && (!i || lap.t[i] >= lap.t[i - 1]));
      lap.t[i] = Math.min(ms, lap.t[i]);
      check(lap.v[i] >= 0 && lap.v[i] <= 1500 && lap.gas[i] >= 0 && lap.gas[i] <= 1 &&
        lap.brake[i] >= 0 && lap.brake[i] <= 1);
    }
    check(lap.t[n - 1] > 0);
    return lap;
  });
  const labels = [];
  for (const [key, value] of Object.entries(header)) {
    const m = key.match(/^name\.([1-9]\d{0,3})$/);
    if (!m || +m[1] > n || !value || value.length > 82 || !/^[LR]\|/.test(value)) continue;
    const label = value.slice(2).trim().replace(/ +/g, " ");
    if (!label || /[<>|#%\\\p{Cc}\p{Cf}\p{Cs}\uFFFD\u2028\u2029]/u.test(value.slice(2)) ||
        new TextEncoder().encode(value.slice(2)).length > 80) continue;
    // Mirror Names.clean. A generic section number would imply that
    // PaceCoach numbering follows the official circuit map.
    const id = label.toLowerCase().replace(/ł/g, 'l').replace(/ß/g, 'ss')
      .normalize('NFD').replace(/\p{M}/gu, '').replace(/[^a-z0-9]+/g, ' ').trim();
    if (id.length < 2 || /^(unknown|unnamed|straight|start finish|pit lane)$/.test(id) ||
        /^(turn|t|section|sector|zakret|kurve|corner|bend|curve|sektor)? *\d+[a-z]?$/.test(id)) continue;
    labels.push({ cell: +m[1] - 1, dir: value[0] === 'L' ? 'left' : 'right', label });
  }
  return { track: header.track, car: header.car, flip: header.left === '-1' ? -1 : 1, n, laps, labels };
}

// A driven line can move, split or merge turns relative to the live spline.
// Only a unique, same-direction match within 45 m earns a name. Keep the
// reconstructed numbering even if the original turn sequence was different.
function labelTurns(corners, labels, n, lengthM) {
  const claimed = new Map();
  for (const {cell, dir, label} of labels) {
    let pick, best = Infinity;
    for (const c of corners) {
      if (c.dir !== dir) continue;
      const d = Math.abs(Math.round(c.pos * n) - cell);
      const gap = Math.min(d, n - d);
      if (gap < best) { best = gap; pick = c; }
      else if (gap === best) pick = null;
    }
    if (pick && best * lengthM <= 45 * n) claimed.set(pick, claimed.has(pick) ? null : label);
  }
  corners.forEach((c, i) => {
    c.tag = c.name = 'T' + (i + 1);
    const nickname = claimed.get(c);
    if (nickname) {
      c.nickname = nickname;
      c.name += ' · ' + nickname;
    }
  });
}

// Same curvature, same-direction merge and apex rules as Track.build. The
// saved reference is a driven path, so these turns approximate the AI line.
function circuit(lap, flip, labels = []) {
  const x = lap.x.map(v => v * flip), z = lap.z, n = x.length;
  const wrap = i => (i % n + n) % n;
  const track = x.flatMap((v, i) => [v, z[i]]);
  const distance = x.map((v, i) => Math.hypot(x[wrap(i + 1)] - v, z[wrap(i + 1)] - z[i]));
  const lengthM = distance.reduce((a, b) => a + b, 0), cell = lengthM / n;
  if (lengthM < 100 || lengthM > 250000) throw new Error('No usable track geometry in these laps.');
  const chord = Math.max(1, Math.round(4 / cell)), half = Math.round(3 / cell);
  const head = x.map((_, i) => {
    const a = wrap(i - chord), b = wrap(i + chord);
    return Math.atan2(z[b] - z[a], x[b] - x[a]);
  });
  const raw = head.map((_, i) => {
    const a = wrap(i - 1), d = head[wrap(i + 1)] - head[a], span = distance[a] + distance[i];
    return span > 1e-6 ? Math.atan2(Math.sin(d), Math.cos(d)) / span : 0;
  });
  const curve = raw.map((_, i) => {
    let sum = 0;
    for (let j = -half; j <= half; j++) sum += raw[wrap(i + j)];
    return sum / (2 * half + 1);
  });
  const threshold = 1 / 300, start = Math.max(0, curve.findIndex(v => Math.abs(v) < threshold));
  const runs = [];
  for (let j = 0; j < n; j++) {
    const v = curve[wrap(start + j)];
    if (Math.abs(v) <= threshold) continue;
    const sign = Math.sign(v), last = runs[runs.length - 1];
    if (last && last.sign === sign && (j - last.to - 1) * cell <= 15) last.to = j;
    else runs.push({ from: j, to: j, sign });
  }
  const corners = [];
  for (const {from, to, sign} of runs) {
    let angle = 0, peak = 0;
    for (let j = from; j <= to; j++) {
      const i = wrap(start + j);
      angle += curve[i] * distance[i];
      peak = Math.max(peak, Math.abs(curve[i]));
    }
    const degrees = Math.abs(angle * 180 / Math.PI);
    if (degrees < 15 || !peak) continue;
    let a = from, b = to;
    while (Math.abs(curve[wrap(start + a)]) < peak * .95) a++;
    while (Math.abs(curve[wrap(start + b)]) < peak * .95) b--;
    const apex = wrap(start + Math.floor((a + b) / 2)), radius = 1 / peak;
    const sev = radius < 20 || (radius < 35 && degrees >= 135) ? 'hairpin'
      : radius < 40 ? 'tight' : radius < 80 ? 'medium' : radius < 150 ? 'fast' : 'kink';
    corners.push({ dir: sign > 0 ? 'left' : 'right', sev, from: wrap(start + from),
      to: wrap(start + to), x: x[apex], z: z[apex], pos: apex / n });
  }
  corners.sort((a, b) => a.pos - b.pos);
  labelTurns(corners, labels, n, lengthM);
  return { track, corners, lengthM };
}

function readSession(text, comboText, version) {
  const session = readPaceFile(text);
  const { laps, n, flip, car, track } = session;
  let teacher, warning = '';
  if (comboText) {
    try {
      const pair = readPaceFile(comboText, true);
      if (pair.n === n && pair.track === track && pair.car === car && pair.laps[0].valid) {
        teacher = pair.laps[0];
      }
    } catch { /* A bad optional reference must not hide a good session. */ }
    if (!teacher) warning = 'No matching valid teacher lap. Using the session alone.';
  }
  const best = laps.reduce((b, l) => l.valid && (!b || l.ms < b.ms) ? l : b, null);
  const ref = teacher || best, line = ref || laps[0];
  const refName = teacher ? 'Teacher' : best ? 'Session best' : null;
  const replay = {
    ...circuit(line, flip, session.labels), mode: 'real', version, reconstructed: false, telemetryOnly: true,
    fps: 15, teacherMs: ref?.ms ?? null, refName, carMs: null, laps: [], frames: [],
    hud: [460, 390], says: [], palette: [], calls: [], runs: [],
    zone: line.v.map((_, i) => line.brake[i] > .1 ? 'b' : line.gas[i] >= .9 ? 'g' : 'c').join('')
  };
  const total = laps.reduce((sum, lap) => sum + lap.ms, 0);
  if (total > 7200000) throw new Error('This recording exceeds the two-hour replay limit.');
  let elapsed = 0;
  for (const [index, lap] of laps.entries()) {
    const { ms, valid, help, quality } = lap;
    replay.laps.push({ n: index + 1, ms, valid, help, quality, t0: elapsed / 1000,
      focus: null, turn: null, advice: null, level: null, vs: refName || '-' });
    let pos = 0, ghost = 0;
    for (let j = 0; j * 1000 < ms * replay.fps; j++) {
      const time = j * 1000 / replay.fps;
      while (pos + 1 < n && lap.t[pos + 1] <= time) pos++;
      const next = (pos + 1) % n;
      const span = (next ? lap.t[next] : ms) - lap.t[pos];
      const u = span > 0 ? (time - lap.t[pos]) / span : 0;
      const at = (values, i = pos, ratio = u) => values[i] + (values[(i + 1) % n] - values[i]) * ratio;
      const x = at(lap.x) * flip, z = at(lap.z);
      const heading = Math.atan2(lap.z[next] - lap.z[pos], (lap.x[next] - lap.x[pos]) * flip);
      let gx = x, gz = z, gap = null;
      if (ref) {
        while (ghost + 1 < n && ref.t[ghost + 1] <= time) ghost++;
        const width = (ref.t[ghost + 1] ?? ref.ms) - ref.t[ghost];
        const fraction = width > 0 ? Math.min(1, (time - ref.t[ghost]) / width) : 1;
        gx = at(ref.x, ghost, fraction) * flip;
        gz = at(ref.z, ghost, fraction);
        gap = Math.round(time - (next ? at(ref.t) : ref.t[pos] + (ref.ms - ref.t[pos]) * u));
      }
      replay.frames.push([(elapsed + time) / 1000, index + 1, Math.round(time), x, z, heading,
        gx, gz, at(lap.v), at(lap.gas), at(lap.brake), ref ? at(ref.v) : null,
        ref ? at(ref.gas) : 0, ref ? at(ref.brake) : 0, gap, [], (pos + u) / n]);
    }
    elapsed += ms;
  }
  return { replay, car, track, warning };
}

// Substitute the audio slot before user labels enter the document.
// File names, track/car IDs and raw log lines are never interpolated.
function reviewDocument(template, replay) {
  if (!template.includes('/*REPLAY*/null')) throw new Error('Missing replay viewer. Extract the full release.');
  return template.replace('/*AUDIO*/null', '{}')
    .replace('/*REPLAY*/null', () => JSON.stringify(replay).replace(/</g, '\\u003c'));
}
