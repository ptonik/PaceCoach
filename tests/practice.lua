-- Practice brief, multi-turn review and the HUD at speed. Run from repo root.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story, Lesson, cfg = require('story'), require('src/lesson'), require('src/config')
local Practice, S, U = require('src/practice'), require('src/strings'), require('src/util')
local app, state = Story.run({ laps = 3, windows = false })
local panel = require('src/panel')
local function check(condition, message)
  assert(not app.lastError, app.lastError)
  assert(condition, message)
end
local function seen(str)
  for _, t in ipairs(state.texts) do if t:find(str, 1, true) then return true end end
  return false
end

local function draw(label)
  state.texts, state.click = {}, label
  script.windowPanel(1/60)
  check(not state.click, 'missing control ' .. tostring(label))
end

local f = assert(app.lesson.focus)
local brief = assert(Practice.brief(app))
for _, width in ipairs({ 420, 560, 900 }) do
  state.window.x = width
  draw()
  check(seen(brief.action) and seen(brief.goal), 'practice board needs both action and success target')
  draw(S.practice.previous)
  check(panel.reviewTurn == U.wrapIndex(f.k - 1, #app.track.corners), 'previous turn')
  draw(S.practice.following)
  check(panel.reviewTurn == f.k, 'next turn')
  draw(S.practice.follow)
  check(panel.reviewTurn == nil and app.lesson.focus == f, 'review must not change the active lesson')
end
local data = app.reportData()
check(data.focus.goal == brief.goal and data.focus.text == brief.action, 'report disagrees with panel')
app.settings.lessons = false
check(not Practice.brief(app) and not app.reportData().focus, 'disabled lesson leaked into report')
app.settings.lessons = true

local res = { id = 'brakeLate', verdict = {}, detail = { brakeDiffM = -9, exitDiffKmh = 16 } }
local proof = Practice.evidence(res, true)
check(proof:find('9 m late') and proof:find('10 mph down'), proof)
res.detail.throttleDiffM, res.id = 7, 'throttleLate'
check(Practice.evidence(res, false):find('7 m late'), 'throttle and brake deltas have opposite signs')
res.traffic = true
check(Practice.evidence(res, false) == S.coach.traffic, 'traffic cannot be a lesson')
res.traffic, res.id = false, 'offTrack'
check(Practice.evidence(res, false) == S.practice.invalid, 'never reward a shortcut')
check(U.formatDelta(-1) == '0.00' and U.formatDelta(nil) == '--', 'missing times and negative zero')

local lesson = Lesson.new(1, cfg.lesson)
app.lesson = lesson
lesson:record(1, { id = 'brakeEarly', value = 60, lossMs = 550, exitMs = 350 })
lesson:settle(1, 12000, 550, true)
f = lesson:choose()
local exit, full = lesson:thresholds()
check(exit == 140 and full == 220, 'success criteria')
brief = Practice.brief(app)
check(brief.goal:find('140 ms') and brief.goal:find('220 ms'), 'display both split targets')
app.settings.repeatCorner = true
brief = Practice.brief(app)
check(brief.goal:find('140 ms') and not brief.goal:find('220 ms'), 'short drill ends at the exit')
app.settings.repeatCorner = false
lesson:record(1, { id = 'ok', lossMs = 130, exitMs = 80 }, { brakeDiffM = 17, braking = true })
lesson:settle(1, 11580, 130, true)
check(lesson:brakeTargetM(1) == 17, 'hold a successful marker')
check(Practice.brief(app).action == S.practice.repeatBrake, 'do not ask the driver to brake even later')
check(app.reportData().focus.text == S.practice.repeatBrake, 'confirmation in report')

-- A held cue through a change of apex still belongs to the first bend.
local c, other = app.track.corners[1], app.track.corners[2]
app.card = { ready = true, corner = other, cue = 'brake', cueCorner = c, distStartM = 75 }
app.tip = { title = 'Old result', untilT = app.clock + 5 }
app.liveCue, app.spot, app.settings.cornerStrip = nil, nil, false
app.car.brake, app.car.gas = 0, 1
local function hud()
  state.texts = {}
  script.windowMain(1/60)
end
for _, width in ipairs({ 300, 460, 760 }) do
  state.window.x = width
  hud()
  check(seen(c.name) and not seen(other.name), 'the arrow, text and corner number must agree')
  check(seen('BRAKE') and not seen('Old result'), 'suppress stale advice during a cue')
  app.card.cue, app.card.approach, app.card.distBrakeM = nil, 'lift', 40
  hud()
  check(seen('lift in 40 m') and not seen('brake in'), 'a lift is not a brake call')
  app.car.gas = 0
  hud()
  check(not seen('lift in'), 'clear countdown when already lifting')
  app.car.gas = 1
  app.card.cue = 'throttle'
  app.spot = { traffic = true, left = true }
  hud()
  check(seen('CAR LEFT') and not seen('THROTTLE') and not seen('Old result'), 'spotter priority')
  app.card.cue, app.spot = 'brake', nil
end
print('Practice board, timing targets, marker, report, corner review and HUD priorities passed.')
