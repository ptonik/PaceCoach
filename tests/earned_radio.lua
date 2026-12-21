-- Quiet radio has to be earned, one turn at a time.
-- Run from the repository root with luajit tests/earned_radio.lua.
--
-- 0.15.0 was quiet from the first lap: a beginner who went off every lap got
-- one spoken technique call a lap where 0.9.1 gave twelve.
package.path = './?.lua;./tests/?.lua;' .. package.path
local config, Track = require('src/config'), require('src/track')
local Synth, Fake, Story, Fade = require('synth'), require('fake_game'), require('story'), require('src/fade')

local world = Track.build(Synth.line(Synth.rectangle(), 1000), { cfg = config.track, leftSign = 1 })
local direction = { hairpin=true, tight=true, medium=true, fast=true, kink=true, ['then']=true }
local spotter = { car_left=true, car_right=true, three_wide=true, clear=true }
local function technique(clip)
  if clip == 'brake' or clip == 'beep' or spotter[clip] or clip:match('^streak_')
      or clip == 'best_lap' or clip == 'level_up' or clip == 'licence_up' or clip == 'teacher_ready' then return false end
  local name, side = clip:match('^(%a+)_(%a+)$')
  return not (direction[name] and (side == 'left' or side == 'right'))
end

-- One rule, checked directly.
local rule = setmetatable({ turns = {
  { level=1, good=0, misses=0 }, { level=1, good=1, misses=0 }, { level=2, good=0, misses=0 },
  { level=2, good=0, misses=1 }, { level=1, good=0, misses=1 } } }, Fade)
assert(not rule:earned(1), 'quiet before any clean pass')
assert(rule:earned(2) and rule:earned(3), 'a clean pass or an earned level is quiet')
assert(not rule:earned(4) and not rule:earned(5), 'a miss brings the radio back')
assert(not rule:earned(nil) and not rule:earned(9), 'an unknown turn is not earned')

-- A scripted beginner: fixed mistakes, never learns, and four wheels off at
-- two corners on every lap, so no lap ever counts.
local function beginner(quiet, laps)
  Fake.unload()
  local state = Fake.install({ track = world, appDir = '.', store = Story.storeWithTeacher(world) })
  dofile('./PaceCoach.lua')
  local app = package.loaded['src/app']
  local plan = Synth.plan(world, { latG = 1.05, brakeG = 0.95, accelG = 0.45, vmaxMs = 62 }, {
    [1] = { brake = 0.5 }, [2] = { lat = 0.72, lift = true }, [3] = { off = 3.5 },
    [6] = { coastM = 45 }, [7] = { brake = 0.7, lat = 0.8 } })
  local st, frame, seen, heard = {}, 0, 0, {}
  while (st.lapCount or 0) < laps do
    local s = Synth.step(world, plan, st)
    local lap, extra = s.lapCount + 1, nil
    for _, k in ipairs({ 2, 6 }) do
      local at = (world.corners[k].apexCell - 1) / world.n
      if s.pos > at and s.pos < at + 0.02 then extra = { wheelsOutside = 4 } end
    end
    frame = frame + 1
    state.frame, state.officialLapMs = frame, st.lastLapMs or 0
    Fake.drive(s, extra)
    state.car.isLastLapValid = false
    script.update(s.dt)
    script.windowMain(s.dt)
    assert(not app.lastError, app.lastError)
    app.settings.calmRadio = quiet
    heard[lap] = heard[lap] or { count = 0, turns = {}, n = 0 }
    for i = seen + 1, #state.plays do
      if technique(state.plays[i].clip) then
        local h, k = heard[lap], app.segIdx or 0
        h.count = h.count + 1
        if not h.turns[k] then h.turns[k], h.n = true, h.n + 1 end
      end
    end
    seen = #state.plays
  end
  return heard, app
end

local on, app = beginner(true, 4)
local off = beginner(false, 4)
assert(app.settings.calmRadio == true, 'quiet radio is still the default')
for lap = 2, 4 do
  assert(on[lap].count == off[lap].count, string.format(
    'lap %d: a beginner lost coaching to quiet radio (%d of %d calls)', lap, on[lap].count, off[lap].count))
  assert(on[lap].count >= 6 and on[lap].n >= 4, 'coaching should cover the lap, not one turn')
end

-- A driver who does learn: once a turn has earned it, spoken technique there
-- is only for the focus turn or a turn they asked about.
local early, late, quietTurns, seen = 0, 0, {}, 0
Story.run({ laps = 14, windows = false, onFrame = function(a, state, _, lap)
  if a.state ~= 'ready' or not a.fade then seen = #state.plays return end
  for i = seen + 1, #state.plays do
    if technique(state.plays[i].clip) then
      if lap <= 3 then early = early + 1 elseif lap > 11 then late = late + 1 end
    end
  end
  seen = #state.plays
  for k in ipairs(a.fade.turns) do if a.fade:earned(k) then quietTurns[k] = true end end
end })
local earned = 0
for _ in pairs(quietTurns) do earned = earned + 1 end
assert(earned >= 4, 'an improving driver earns quiet turns')
assert(late < early / 2, string.format('the radio should thin out: %d calls early, %d late', early, late))

print(string.format('Earned radio passed. Beginner keeps %d calls over %d turns a lap. Improving driver: %d calls in laps 1-3, %d in laps 12-14, %d turns earned.',
  on[4].count, on[4].n, early, late, earned))
