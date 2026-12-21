-- Run from the repository root with luajit tests/racecraft.lua.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Racecraft = require('src/racecraft')

local function setup()
  local app = {
    car = { speedKmh = 0 }, settings = {}, sim = { online = false },
    support = { mode = 'guided' }, recorder = { lap = { help = 'guided' } },
    track = { n = 1000, lengthM = 1000, corners = {
      { startCell = 101, apexCell = 126, endCell = 151, name = 'T2' },
    } },
    racecraft = Racecraft.new(),
  }
  return app, app.racecraft, app.recorder.lap
end

local function drive(app, plan, edit)
  local cars = { {}, { index = 2, inPit = true } }
  for x = 95, 155 do
    local gap = plan == 1 and 20 or plan == 2 and 0 or (125-x)*.4
    local s = { pos = x/1000, speedKmh = 72, x = x, y = 0, z = 0, lookX = 1, lookZ = 0 }
    local o = { ai = true, index = 1, pos = (x+gap)/1000, speedKmh = plan == 3 and 43.2 or 72,
      x = x+gap, y = 0, z = plan == 1 and 0 or 3 }
    cars[1], cars[2] = o, { index = 2, inPit = true }
    if edit then edit(x, s, o, cars) end
    app.racecraft:frame(app, s, cars, #cars, .05)
  end
end

local function finish(app, lap)
  lap.complete, lap.quality, lap.valid = true, 'traffic', not lap.invalid
  app.recorder.lap = { help = 'guided' }
  app.racecraft:frame(app, app.car, {}, 0, .05)
  app.racecraft:finish(app, lap)
end

for plan = 1, 3 do
  local app, r, lap = setup()
  assert(r:start(app, plan))
  drive(app, plan, function(x, _, _, cars)
    if x > 115 then cars[1], cars[2] = cars[2], cars[1] end
  end)
  assert(r.active.pending and not r.last)
  r:finish(app, {})
  assert(r.active.pending and not r.last)
  finish(app, lap)
  local d = r.last
  assert(not r.active and d and d.index == 1 and d.plan == plan and d.name == 'T2')
  if plan == 1 then assert(math.abs(d.exit - 20) < .1)
  elseif plan == 2 then assert(d.overlap > 2 and d.apex == 0)
  else assert(d.entry > 5 and d.exit < -5 and d.overlap > .3) end
  assert(app.support.mode == 'guided')
  r:reset(app)
  assert(r.last)
  app.restarted = true
  r:reset(app)
  assert(not r.last)
end

for _, edit in ipairs({
  function(_, _, o) o.ai = nil end,
  function(_, _, o) o.ai = false end,
  function(_, _, o) o.index = 3 end,
  function(_, _, o) o.pos = nil end,
  function(_, _, o) o.pos = .18 end,
  function(_, _, o) o.x = 155 end,
  function(_, _, o) o.inPit = true end,
  function(_, s) s.pos = .14 end,
  function(_, s) s.z = 8 end,
  function(_, s) s.lookX = nil end,
  function(_, _, _, cars) cars[1], cars[2] = nil, nil end,
}) do
  local app, r, lap = setup()
  assert(r:start(app, 1))
  drive(app, 1, function(x, ...) if x == 120 then edit(x, ...) end end)
  finish(app, lap)
  assert(not r.last)
end

for _, edit in ipairs({
  function(a) a.sim.online = true end, function(a) a.sim.online = nil end,
  function(a) a.sim.replay = true end, function(a) a.playbackHelp = 'guided' end,
  function(a) a.profile = { active = {} } end, function(a) a.challenges = { shot = {} } end,
  function(a) a.recall = {} end, function(a) a.settings.repeatCorner = true end,
  function(a) a.support.mode = 'solo' end, function(a) a.support.next = 'solo' end,
  function(a) a.plateau = { active = {} } end, function(a) a.school = { active = {} } end,
}) do
  local app, r = setup()
  edit(app)
  assert(not r:start(app, 1))
end

local app, r, lap = setup()
assert(r:start(app, 1))
drive(app, 1)
lap.invalid = 'cut'
finish(app, lap)
assert(not r.last and r.active)
lap = app.recorder.lap
drive(app, 1)
finish(app, lap)
assert(r.last)

for _, scenario in ipairs({ 'stale', 'no overlap', 'mixed', 'incomplete', 'solo', 'jump' }) do
  local a, observer, testLap = setup()
  assert(observer:start(a, 2))
  drive(a, 2, function(x, _, o)
    if scenario == 'stale' and x >= 103 then o.pos, o.x = .103, 103 end
    if scenario == 'no overlap' then o.z = 0 end
  end)
  if scenario == 'mixed' then testLap.mixed = true end
  if scenario == 'solo' then testLap.help = 'solo' end
  if scenario == 'jump' then observer:reset(a) end
  if scenario == 'incomplete' then
    testLap.complete = false
    a.recorder.lap = {}
    observer:frame(a, a.car, {}, 0, .05)
    assert(not observer.active.pending)
  else finish(a, testLap) end
  assert(not observer.last)
end

local Fake, Synth = require('fake_game'), require('synth')
local track = require('src/track').build(Synth.line(Synth.rectangle(), 1000),
  { cfg = require('src/config').track, leftSign = 1 })
local st = Fake.install({ track = track, others = { { ai = true } } })
assert(require('src/sim').selfTest())
local panel = require('src/racecraft_panel')
app.settings.mph = true
st.click = 'Share'
panel.draw(app, 420)
assert(r.active and r.active.plan == 2)
st.click = 'Stop observation'
panel.draw(app, 420)
assert(not r.active)
st.others[1].car.isAIControlled = false
st.click = 'Follow'
panel.draw(app, 420)
assert(not r.active and r.note:find('No AI'))
app.car.speedKmh = 40
st.click = 'Follow'
panel.draw(app, 420)
assert(not r.active)
print('Racecraft   /   OK')
