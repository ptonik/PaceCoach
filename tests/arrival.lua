-- Arriving too fast: the brake bars, the live line and the "too fast" warning.
-- Run from the repository root with luajit tests/arrival.lua.
--
-- The driver here has momentum: braking late means arriving too fast, and too
-- fast in the corner means off the road. Up to 0.15.1 the app said nothing
-- before most of those.
package.path = './?.lua;./tests/?.lua;' .. package.path
local config, Track, U = require('src/config'), require('src/track'), require('src/util')
local Synth, Fake, Story = require('synth'), require('fake_game'), require('story')
local Entry = require('src/entry')

local G = 9.81
local world = Track.build(Synth.line(Synth.rectangle(), 1000), { cfg = config.track, leftSign = 1 })
local n, cellM = world.n, world.cellM
local CAR = { lat = 1.42, brk = 1.3, acc = 0.45, vmax = 70 }

local function curve(lat, brakeG, margin)
  local lim, env = {}, {}
  for i = 1, n do
    local k = math.abs(world.curv[i])
    lim[i] = k > 1e-4 and math.min(CAR.vmax, math.sqrt(lat * G / k)) or CAR.vmax
    env[i] = lim[i] * (margin or 1)
  end
  for _ = 1, 2 do
    for j = n, 1, -1 do env[j] = math.min(env[j], math.sqrt(env[j % n + 1] ^ 2 + 2 * brakeG * G * world.ds[j])) end
  end
  return lim, env
end

local function gauss() return math.sqrt(-2 * math.log(1 - math.random())) * math.cos(2 * math.pi * math.random()) end

-- o: lat, brk = what the car can do; use = braking the driver plans with;
-- margin = share of the corner speed they aim for; lateM +- jit = metres late
-- on the brakes; press = pedal; teacher, laps, opts (stand-in options);
-- setup(app) runs once the track is read, each(app, state, s) after every frame.
local function drive(o)
  local lat, brk = o.lat or CAR.lat, o.brk or CAR.brk
  math.randomseed(7)
  Fake.unload()
  local opts = o.opts or {}
  opts.track, opts.appDir = world, '.'
  opts.store = o.teacher and Story.storeWithTeacher(world) or {}
  local state = Fake.install(opts)
  dofile('./PaceCoach.lua')
  local app = package.loaded['src/app']
  local lim, env = curve(lat, o.use, o.margin)
  local late = {}
  local function roll(k) late[k] = ((o.lateM or 0) + gauss() * (o.jit or 0)) / cellM end
  for k = 1, #world.corners do roll(k) end
  local r = { made = 0, off = 0, told = 0, nagged = 0, lead = 0, silent = {} }
  local dist, v, t, laps, lastMs, off, frame = 0, 20, 0, 0, 0, 0, 0
  local prev, cur, lastCue
  local function close()
    if not cur then return end
    if cur.off then
      r.off = r.off + 1
      if cur.lead then r.told, r.lead = r.told + 1, r.lead + cur.lead
      else r.silent[cur.k] = (r.silent[cur.k] or 0) + 1 end
    else
      r.made = r.made + 1
      if cur.lead then r.nagged = r.nagged + 1 end
    end
  end
  while laps < (o.laps or 12) do
    frame = frame + 1
    local f = dist / world.lengthM * n
    local cell = math.floor(f) % n + 1
    local k, kd, owner, od
    for i, c in ipairs(world.corners) do
      local d = U.forward(cell, c.apexCell, n)
      if not kd or d < kd then k, kd = i, d end
      d = U.forward(cell, U.wrapIndex(c.endCell + math.floor(30 / cellM), n), n)
      if not od or d < od then owner, od = i, d end
    end
    if prev ~= k then
      if prev then roll(prev) end
      prev = k
    end
    if not cur or cur.k ~= owner then
      close()
      cur = { k = owner }
    end
    local want = env[U.wrapIndex(cell - math.floor(late[k] + 0.5), n)]
    off = math.max(0, off - 1 / 60)
    local gas, brake = 1, 0
    if v > want then gas, brake = 0, o.press or 1 elseif v > want - 0.4 then gas = 0.3 end
    if v <= env[cell] * 0.99 and brake > 0 then gas, brake = 0.2, 0 end
    local a = off > 0 and -0.5 * G or brake > 0 and -brk * G * brake or gas >= 1 and CAR.acc * G or 0
    if off <= 0 and lim[cell] < CAR.vmax and v > lim[cell] * 1.03 then off, cur.off = 1.6, true end
    local p, q, fr = world.points[cell], world.points[cell % n + 1], f - math.floor(f)
    local s = { pos = dist / world.lengthM, t = t * 1000, lapCount = laps, dt = 1 / 60, v = v * 3.6, speedMs = v,
      gas = off > 0 and 0 or gas, brake = brake, steer = math.deg(math.atan(2.6 * world.curv[cell])) * 12,
      gear = math.min(6, 1 + math.floor(v * 3.6 / 45)), x = p.x + (q.x - p.x) * fr, z = p.z + (q.z - p.z) * fr }
    state.frame, state.officialLapMs = frame, lastMs
    Fake.drive(s, off > 0 and { wheelsOutside = 4 } or nil)
    script.update(1 / 60)
    if o.setup and app.entry then o.setup(app, state) o.setup = nil end
    if o.each and app.entry then o.each(app, state, s, cell) end
    assert(o.mayFail or not app.lastError, app.lastError)
    local cue = app.liveCue
    if cue and cue ~= lastCue and cue.id == 'tooFast' and not cur.lead and not cur.off then
      local d = U.forward(cell, world.corners[owner].startCell, n)
      assert(d < n / 2, 'too late: the warning came after turn-in at T' .. owner)
      cur.lead = d * cellM / v
    end
    lastCue = cue
    v = U.clamp(v + a / 60, 5, CAR.vmax)
    dist, t = dist + v / 60, t + 1 / 60
    if dist >= world.lengthM then dist, lastMs, t, laps = dist - world.lengthM, t * 1000, 0, laps + 1 end
  end
  return r, app, state
end

-- 1. The warning comes when it should, and stays away when it should ----------
local function report(name, r)
  print(string.format('  %-30s ran off %2d, warned first %2d (%.1f s before turn-in)   made it %2d, warned anyway %d',
    name, r.off, r.told, r.told > 0 and r.lead / r.told or 0, r.made, r.nagged))
end
local late = drive({ teacher = true, use = 1.2, margin = 0.97, lateM = 14, jit = 8 })
report('late on the brakes', late)
assert(late.off >= 30 and late.told >= late.off * 0.75, 'most run-offs should be called in advance')
assert(late.lead / late.told >= 0.7, 'the call must leave time to act on it')
assert(late.nagged <= 2, 'a corner that works out should stay quiet')
for k, count in pairs(late.silent) do
  assert(k == 4 or count <= 4, 'too many silent run-offs at T' .. k)   -- T4 follows T3 without a straight
end
local soft = drive({ teacher = true, use = 1.1, margin = 0.97, jit = 8, press = 0.6 })
report('soft on the brakes', soft)
assert(soft.told >= soft.off * 0.75 and soft.nagged <= 2, 'half a pedal is called too')
local alone = drive({ use = 1.2, margin = 0.97, lateM = 14, jit = 8 })
report('late, and no teacher lap', alone)
assert(alone.told >= alone.off * 0.5 and alone.nagged == 0, 'without a teacher it learns from the run-offs')
local careful = drive({ teacher = true, use = 0.7, margin = 0.85, laps = 6 })
report('careful', careful)
assert(careful.off == 0 and careful.nagged == 0, 'a careful driver never hears it')
local quick = drive({ teacher = true, lat = 1.5, brk = 1.4, use = 1.33, margin = 0.98, jit = 3 })
report('quicker than the teacher', quick)
assert(quick.nagged <= quick.made * 0.15, 'being quicker than the teacher is not too fast')

-- 2. The rules, one at a time --------------------------------------------------
local _, env = curve(1.2, 1.1)
local plan = { env = env }
local c1 = world.corners[1]
local function approach(e, kmh, extra)
  -- Keeps the speed up all the way to turn-in; returns the first warning's distance.
  local at
  for d = math.floor(260 / cellM), 0, -1 do
    local inp = { cell = U.wrapIndex(c1.startCell - d, n), v = kmh / 3.6, off = false, plan = plan,
      brakeMs2 = 1.1 * G, bench = true, leadS = 0.3 }
    for key, value in pairs(extra or {}) do inp[key] = value end
    local _, hot = e:update(inp, cellM / (kmh / 3.6))
    if hot then
      assert(hot == 1 and not at, 'one warning per approach, for the right corner')
      at = d * cellM
    end
  end
  return at
end
local function through(e, kmh, off)
  for d = 0, math.floor((c1.lengthM + 60) / cellM) do
    e:update({ cell = U.wrapIndex(c1.startCell + d, n), v = kmh / 3.6, off = off and d == 6, plan = plan,
      brakeMs2 = 1.1 * G, bench = true, leadS = 0.3 }, 0.05)
  end
end
local e = Entry.new(world, config.entry)
local first = approach(e, 150)
assert(first and first > 25, 'arriving flat out is called well before turn-in')
through(e, 90, true)
assert(e.memory[1].off and math.abs(e.memory[1].off * 3.6 - 150) < 1, 'it remembers the speed at turn-in')
e:reset()
assert(e.memory[1].off, 'a teleport does not wipe what was learned')
assert(approach(e, 150) > first, 'after a run-off the same speed is called sooner')
through(e, 90, false)
assert(not e.memory[1].off and e.memory[1].ok, 'making it at that speed clears the corner')
assert(not approach(Entry.new(world, config.entry), 45), 'slow enough already: silence')
local slow = Entry.new(world, config.entry)
approach(slow, 45)
through(slow, 45, true)
assert(not (slow.memory[1] and slow.memory[1].off) and slow.counts.off == 1, 'a run-off after a slow entry is not blamed on speed')
assert(not approach(Entry.new(world, config.entry), 150, { plan = false }), 'no plan, no opinion')

-- 3. The bars ------------------------------------------------------------------
local Edges = require('src/edges')
for _, size in ipairs({ { 5120, 1440 }, { 3440, 1440 }, { 1920, 1080 }, { 1280, 1024 }, { 5760, 1080 } }) do
  for _, spread in ipairs({ 0.4, 1, 2 }) do
    local mid, reach, top, bottom, w = Edges.layout(size[1], size[2], spread)
    assert(mid + reach + w * config.edges.redWidth <= size[1] and reach > w, 'bars stay on a ' .. size[1] .. ' wide screen')
    assert(top > 0 and bottom < size[2] and bottom > top)
  end
end
local _, wide = Edges.layout(5120, 1440, 1)
local _, normal = Edges.layout(2560, 1440, 1)
assert(wide == normal, 'an ultrawide does not push the bars further out')

local seen, played = { approach = 0, brake = 0, red = 0, gap = 0, calls = 0 }, 0
local _, app = drive({ teacher = true, use = 1.2, margin = 0.97, lateM = 14, jit = 8, laps = 3, each = function(a, state)
  local out = a.entry.out
  script.fullscreenUI()
  local bars = package.loaded['src/edges'].bars
  local mode = out.corner and a.fade:mode(a.recorder.lap, out.corner)
  local want = out.phase ~= 'off' and (mode == 'guided' or mode == 'light') and 2 or 0
  assert(bars == want, 'bars and state disagree in ' .. tostring(mode))
  if bars > 0 then
    seen[out.phase] = seen[out.phase] + 1
    if out.red then seen.red = seen.red + 1 end
    assert(out.fill >= 0 and out.fill <= 1)
  end
  -- Full bars and the word "brake" are the same moment.
  for i = played + 1, #state.plays do
    if state.plays[i].clip == 'brake' then
      seen.calls = seen.calls + 1
      if not (out.phase == 'brake' or out.phase == 'approach' and out.fill > 0.9) then seen.gap = seen.gap + 1 end
    end
  end
  played = #state.plays
  if bars == 0 then return end
  local sim = state.sim
  for _, key in ipairs({ 'isPaused', 'isReplayActive' }) do
    sim[key] = true
    a.sim.paused, a.sim.replay = sim.isPaused, sim.isReplayActive
    script.fullscreenUI()
    assert(package.loaded['src/edges'].bars == 0, 'no bars while ' .. key)
    sim[key] = false
    a.sim.paused, a.sim.replay = false, false
  end
  a.settings.brakeBars = false
  script.fullscreenUI()
  assert(package.loaded['src/edges'].bars == 0, 'the setting switches them off')
  a.settings.brakeBars = true
end })
assert(seen.approach > 50 and seen.brake > 50 and seen.red > 20, 'all three states are shown')
assert(seen.calls >= 10 and seen.gap <= 1, string.format('bars and voice agree (%d of %d apart)', seen.gap, seen.calls))
assert(app.liveCounts.tooFast and app.reportData().arrival.hot > 0, 'the report counts the warnings')

-- Solo means nothing on the screen and nothing said, however fast you arrive.
local soloFrames = 0
drive({ teacher = true, use = 1.2, margin = 0.97, lateM = 14, laps = 3,
  setup = function(a) a.support:select('solo') end,
  each = function(a)
    script.fullscreenUI()
    if a.cueMode == 'solo' then
      soloFrames = soloFrames + 1
      assert(package.loaded['src/edges'].bars == 0, 'no bars in Solo')
      assert(not (a.liveCue and a.liveCue.id == 'tooFast'), 'no warning in Solo')
    end
  end })
assert(soloFrames > 1000, 'the Solo check has to run in Solo')

-- 4. An older CSP build, or a drawing error, costs the bars and nothing else ---
local _, old = drive({ teacher = true, use = 1.2, laps = 2, opts = { remove = { 'ac.getUI' } },
  each = function() script.fullscreenUI() end })
assert(package.loaded['src/edges'].status:find('not available', 1, true), package.loaded['src/edges'].status)
assert(old.state == 'ready' and #old.laps >= 1, 'coaching goes on without the bars')
local broke, broken = 0, nil
_, broken = drive({ teacher = true, use = 1.2, laps = 2, mayFail = true, each = function()
  local real = rawget(ui, 'drawRectFilled')
  rawset(ui, 'drawRectFilled', function() broke = broke + 1 error('drawing failed') end)
  script.fullscreenUI()
  rawset(ui, 'drawRectFilled', real)
  script.windowMain(1 / 60)
end })
assert(broke > 0 and broken.state == 'ready' and #broken.laps >= 1, 'a drawing error stays inside the bars')

-- 5. The line: red comes closer when you are faster ----------------------------
local function redAt(kmh, live)
  local found
  drive({ teacher = true, use = 1.2, laps = 1, setup = function(a) a.settings.liveLine = live end,
    each = function(a, state, s, cell)
      if found or not a.benchPlan or not a.entry or U.forward(cell, world.corners[2].startCell, n) ~= math.floor(200 / cellM) then return end
      a.car.speedKmh = kmh
      local real, best = render.quad, nil
      rawset(render, 'quad', function(p1, p2, p3, p4, color)
        if color.r > 0.8 and color.g < 0.3 and color.mult > 0.5 and math.abs(p1.y - p3.y) < 0.02 then
          local d = math.sqrt((p1.x - s.x) ^ 2 + (p1.z - s.z) ^ 2)
          if not best or d < best then best = d end
        end
        return real(p1, p2, p3, p4, color)
      end)
      script.draw3D()
      rawset(render, 'quad', real)
      found = best or math.huge
    end })
  return assert(found, 'the line was never looked at')
end
local slowRed, fastRed, veryFast = redAt(110, true), redAt(160, true), redAt(200, true)
assert(veryFast < fastRed and fastRed < slowRed, string.format('red starts at %.0f, %.0f, %.0f m', slowRed, fastRed, veryFast))
assert(redAt(110, false) == redAt(200, false), 'with the setting off the line shows the benchmark, as before')
print(string.format('  red starts %.0f m away at 110 km/h, %.0f m at 160, %.0f m at 200', slowRed, fastRed, veryFast))
print('arrival: warnings, bars, line and fallbacks passed')
