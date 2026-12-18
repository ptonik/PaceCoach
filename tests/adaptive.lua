-- Real app callbacks across mode boundaries, with the strict stand-in game.
-- Run from the repository root with luajit tests/adaptive.lua.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story, Fake = require('story'), require('fake_game')
local Support = require('src/support')

local function panel(st, click)
  st.texts, st.click = {}, click
  script.windowPanel(1/60)
  assert(not st.click, 'Missing button ' .. tostring(click))
  return table.concat(st.texts, ' ')
end
-- Check both new sounds and clips still playing or queued as a corner
-- changes. A direction is a pace note, not a coaching cue like move_left.
local direction = { hairpin=true, tight=true, medium=true, fast=true, kink=true, ['then']=true }
local function allowed(mode, clip)
  if mode == 'guided' then return end
  assert(mode ~= 'solo', 'speech in a quiet corner: ' .. clip)
  if mode == 'light' and (clip == 'brake' or clip == 'beep') then return end
  local name, side = clip:match('^(%a+)_(%a+)$')
  assert(direction[name] and (side == 'left' or side == 'right'), mode .. ': ' .. clip)
end

local seen, calls = {}, { guided = 0, light = 0, route = 0, solo = 0 }
local n, firstQuiet, firstSolo = 0, nil, nil
local app, state = Story.run({ laps = 30, windows = false,
  onFrame = function(a, st, sample, lap)
    if a.state ~= 'ready' then return end
    local mode, plan = a.cueMode, a.recorder.lap.turnPlan
    local turn = a.card.cueCorner or a.card.brakeFor or a.card.corner
    assert(mode == plan[turn.index], 'cue differs from the frozen plan for ' .. turn.name)
    local v = require('src/voice')
    assert(v.mode == mode, 'radio and display disagree at ' .. turn.name)
    if mode ~= 'guided' then
      assert(not a.liveCue and not a.tip, 'old coaching survived a change of mode')
    end
    if mode == 'solo' then
      assert(not v.talking())
      if a.support.mode == 'solo' then firstSolo = firstSolo or lap
      else firstQuiet = firstQuiet or lap end
    end
    if v.playing then allowed(mode, v.playing.clip) end
    for _, item in ipairs(v.queue) do allowed(mode, item.clip) end
    for i = n + 1, #st.plays do
      allowed(mode, st.plays[i].clip)
      calls[mode] = calls[mode] + 1
    end
    n = #st.plays
    if st.frame % 19 ~= 0 then return end
    st.window.x, st.texts = 420, {}
    a.settings.beginner = false
    local quads = st.quads
    script.windowMain(1/60)
    script.draw3D()
    local hud = table.concat(st.texts, ' ')
    if mode == 'guided' then
      if st.quads > quads then seen.guided = true end
    else
      assert(st.quads == quads and not hud:find('FOCUS') and not hud:find('gear,'), hud)
      assert(not hud:lower():find('throttle') and not hud:find('km/h'), hud)
      if mode == 'light' then
        seen.light = seen.light or hud:find('LIGHT')
        seen.brake = seen.brake or hud:find('BRAKE')
      elseif mode == 'route' then
        assert(hud:find('ROUTE') and not hud:lower():find('brake') and not hud:lower():find('lift'), hud)
        seen.route = true
      elseif mode == 'solo' then
        if a.support.mode == 'solo' then
          assert(hud == 'SOLO Spotter only', hud)
          seen.solo = true
        else
          assert(hud == 'QUIET Quiet corner', hud)
          seen.quiet = true
        end
        script.windowMap(1/60)
        assert(table.concat(st.texts, ' ') == hud, 'map revealed a quiet turn')
      end
    end
  end,
  onLap = function(a, st, i)
    local r, s = a.laps[#a.laps], a.support
    local expected = i <= 4 and 'guided' or i <= 20 and 'adaptive' or 'solo'
    assert(r.quality == 'clean' and r.help == expected, 'wrong attribution at lap ' .. i)
    assert(#r.plan == #a.track.corners)
    local quiet = 0
    for k, mode in ipairs(r.plan) do
      if mode == 'solo' then quiet = quiet + 1 end
      if expected ~= 'adaptive' then assert(mode == expected) end
      if r.turns[k] then assert(r.turns[k].help == mode, 'wrong help recorded for T' .. k) end
    end
    if expected == 'adaptive' then
      assert(r.varied and quiet < #r.plan and not s.rows[i].splits)
      if quiet > 0 then seen.mixed = true end
    end
    assert(s.stats.guidedN == math.min(4, i) and s.stats.soloN == math.max(0, i - 20))
    if i < 23 then assert(not s.stats.soloMs and not s.split) end
    if i < 26 then assert(not s.stats.previousMs) end
    -- The first three independent laps can be compared with the Guided
    -- set. Check the actual link before the comparison changes at six.
    if i == 23 then
      local split = assert(s.split)
      assert(split.against == 'guided')
      local report = st.store[a.reference:reportPath(a.trackId, a.carId)]
      assert(report:find(split.text, 1, true))
      local speed = a.car.speedKmh
      a.car.speedKmh = 0
      panel(st, 'Progress')
      panel(st, 'Review T' .. split.k .. ' in Learn')
      assert(require('src/panel').studyTurn == split.k)
      a.car.speedKmh = speed
    end
  end,
})
for _, key in ipairs({ 'guided', 'light', 'brake', 'route', 'quiet', 'mixed', 'solo' }) do
  assert(seen[key], 'never observed ' .. key)
end
assert(firstQuiet < firstSolo and firstSolo == 21 and calls.guided > 0 and calls.solo == 0)
local s = app.support
local t = s.stats
assert(t.clean == 10 and t.attempts == 10 and t.soloN == 10)
-- The simulated learner can only respond to an instruction it heard.
-- Once the coach goes quiet there is no new change in this fixture.
assert(t.soloMs < t.guidedMs and math.abs(t.soloMs - t.previousMs) <= t.previousMs * .001)
assert(not s.split, 'the earlier Guided comparison must not masquerade as a Solo gain')
local report = state.store[app.reference:reportPath(app.trackId, app.carId)]
assert(report:find('10 of 10 recent attempts') and report:find('Solo now steady', 1, true))
assert(not report:find('median T%d+ split'))
app.car.speedKmh = 0
local board = panel(state, 'Progress')
assert(board:find('LAST 3 CLEAN SOLO LAPS') and board:find('Steady'))
panel(state, 'Guided')
assert(s.next == 'guided' and s.mode == 'solo')
panel(state, 'Auto')
assert(s.mode == 'solo' and s.next == 'solo')
local prior = state.store[app.progressPath]
local savedTurns = assert(state.store[app.fadePath])

-- Restore earned help and independent splits across sessions. Include a cut
-- reported by the game after crossing, plus traffic even with spotter off.
local checked, sawSide, heardSide
local nextApp, nextState = Story.run({ store = state.store, laps = 4, windows = false,
  fake = { others = { { model = 'other' } } },
  onFrame = function(a, st, sample, i)
    if not checked and a.state == 'ready' then
      local p = a.support
      assert(p.mode == 'solo' and p.stats.soloMs == t.soloMs and not p.split)
      assert(p.stats.previousMs == t.previousMs and p.stats.guidedN == 4)
      assert(a.fade.loaded and a.fade:encode(a.track) == savedTurns, 'turn progress must survive reload')
      checked = true
    end
    local beside = (i == 1 or i == 2) and sample.pos > .12 and sample.pos < .23
    a.settings.spotter = i ~= 2
    if beside then
      Fake.driveOther(1, sample, { offLeftM = 2.6 })
    else
      local far = {}
      for k, v in pairs(sample) do far[k] = v end
      far.pos = (sample.pos + .5) % 1
      Fake.driveOther(1, far)
    end
    if a.spot and a.spot.left then
      st.texts = {}
      script.windowMain(1/60)
      sawSide = table.concat(st.texts, ' '):find('CAR LEFT') ~= nil
    end
    st.car.isLastLapValid = i < 4
  end,
})
for _, event in ipairs(nextState.plays) do
  assert(event.clip == 'car_left' or event.clip == 'clear', event.clip)
  if event.clip == 'car_left' then heardSide = true end
end
assert(sawSide and heardSide and checked, 'the spotter must still work')
assert(nextApp.laps[1].quality == 'traffic' and nextApp.laps[2].quality == 'traffic')
assert(nextApp.laps[3].quality == 'invalid' and nextApp.laps[4].quality == 'invalid')
assert(nextApp.support.next == 'route' and nextApp.support.mode == 'solo')
assert(nextApp.support.stats.attempts == 10 and nextApp.support.stats.clean == 8)

-- Forced Solo starting on a timing line, including an AI-driven lap.
local forced = Story.run({ laps = 3, windows = false, onFrame = function(a, st, sample, lap)
  if st.frame == 40 then
    panel(st, 'Progress')
    panel(st, 'Solo')
    assert(a.support.mode == 'guided' and a.support.next == 'solo')
  end
  st.car.isAIControlled = lap == 2 and sample.pos > .2 and sample.pos < .4
end })
assert(forced.laps[2].quality == 'skip' and forced.laps[3].help == 'solo')
assert(forced.support.stats.soloN == 1 and forced.support.earned == 'guided')
assert(#Support.load(prior, app.trackId, app.carId, app.n).rows == 30)
assert(not app.lastError and not nextApp.lastError and not forced.lastError)
print(string.format('Adaptive integration passed. Guided %d calls, Light %d, Route %d, Solo %d. Spotter, validity, manual controls, history and report passed.',
  calls.guided, calls.light, calls.route, calls.solo))
