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
local seen, calls = {}, { guided = 0, light = 0, route = 0, solo = 0 }
local n, firstSolo = 0, nil
local app, state = Story.run({ laps = 20, windows = false,
  onFrame = function(a, st, sample, lap)
    local mode = a.support.mode
    local v = require('src/voice')
    if mode == 'solo' then
      firstSolo = firstSolo or lap
      assert(not v.talking() and not a.liveCue and not a.tip)
    end
    for i = n + 1, #st.plays do
      local clip = st.plays[i].clip
      calls[mode] = calls[mode] + 1
      local route = clip:match('_left$') or clip:match('_right$')
      if mode == 'light' then assert(route or clip == 'brake' or clip == 'beep', clip) end
      if mode == 'route' then assert(route, clip) end
      assert(mode ~= 'solo', clip)
    end
    n = #st.plays
    if a.state ~= 'ready' or st.frame % 19 ~= 0 then return end
    st.window.x, st.texts = 420, {}
    a.settings.beginner = false
    local quads = st.quads
    script.windowMain(1/60)
    script.draw3D()
    local hud = table.concat(st.texts, ' ')
    if mode == 'guided' then
      if st.quads > quads then seen.guided = true end
    else
      assert(st.quads == quads and not hud:find('FOCUS') and not hud:find('gear,'))
      if mode == 'light' then seen.light = seen.light or hud:find('LIGHT') end
      if mode == 'route' then
        seen.route = seen.route or hud:find('ROUTE')
        assert(not hud:lower():find('brake') and not hud:lower():find('throttle'))
      end
      if mode == 'solo' then
        assert(hud == 'SOLO Spotter only', hud)
        script.windowMap(1/60)
        assert(table.concat(st.texts, ' ') == hud)
        seen.solo = true
      end
    end
  end,
  onLap = function(a, st, i)
    local r = a.laps[#a.laps]
    local expected = i <= 4 and 'guided' or i <= 8 and 'light' or i <= 12 and 'route' or 'solo'
    assert(r.quality == 'clean' and r.help == expected, 'wrong attribution at lap ' .. i)
    assert(a.support.stats.soloN == math.max(0, i - 12))
    if i == 15 then assert(a.support.split and a.support.split.against == 'guided') end
    if i == 17 then assert(not a.support.stats.previousMs) end
  end,
})
for mode in pairs(calls) do assert(seen[mode], mode) end
assert(firstSolo == 13 and calls.guided > calls.light and calls.light > calls.route and calls.route > 0 and calls.solo == 0)
local s = app.support
local t = s.stats
assert(t.clean == 8 and t.attempts == 8 and t.soloMs < t.previousMs and t.previousMs < t.guidedMs)
assert(s.split and s.split.against == 'solo')
local report = state.store[app.reference:reportPath(app.trackId, app.carId)]
assert(report:find('8 of 8 recent attempts') and report:find(s.split.text, 1, true))
local board = panel(state, 'Progress')
assert(board:find('LAST 3 CLEAN SOLO LAPS') and board:find('faster'))
local k = s.split.k
app.car.speedKmh = 0
panel(state, 'Review T' .. k .. ' in Learn')
assert(require('src/panel').studyTurn == k)
panel(state, 'Progress')
panel(state, 'Guided')
assert(s.next == 'guided' and s.mode == 'solo')
panel(state, 'Auto')
assert(s.mode == 'solo' and s.next == 'solo')
local prior = state.store[app.progressPath]

-- Restore earned help and independent splits across sessions. Include a cut
-- reported by the game after crossing, plus traffic even with spotter off.
local checked, sawSide, heardSide
local nextApp, nextState = Story.run({ store = state.store, laps = 4, windows = false,
  fake = { others = { { model = 'other' } } },
  onFrame = function(a, st, sample, i)
    if not checked and a.state == 'ready' then
      local p = a.support
      assert(p.mode == 'solo' and p.stats.soloMs == t.soloMs and p.split.text == s.split.text)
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
assert(#Support.load(prior, app.trackId, app.carId, app.n).rows == 20)
assert(not app.lastError and not nextApp.lastError and not forced.lastError)
print(string.format('Adaptive integration passed. Guided %d calls, Light %d, Route %d, Solo %d. Spotter, validity, manual controls, history and report passed.',
  calls.guided, calls.light, calls.route, calls.solo))
