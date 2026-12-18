-- End-to-end Learn, including an unassisted lap and a fresh game session.
-- Run with luajit tests/study.lua from the repository root.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story, Recall = require('story'), require('src/recall')
local function seen(st, message)
  return table.concat(st.texts, ' '):find(message, 1, true) ~= nil
end
local function panel(st, click)
  st.texts, st.click = {}, click
  script.windowPanel(1/60)
  assert(not st.click, 'Missing button ' .. tostring(click))
end

local frames, calls, reference, checkpoint = 0, 0
local app, state = Story.run({ laps = 5, windows = false,
  onLap = function(a, st, i)
    local p = require('src/panel')
    local voice = require('src/voice')
    if i == 1 then
      st.window.x = 420
      a.settings.line3d, a.settings.cones, a.settings.ghostCar = true, true, true
      a.settings.cornerStrip, a.settings.voice, a.settings.brakeSound = true, true, true
      a.settings.showTips = true
      panel(st, 'Why this corner?')
      assert(p.tab == 'Learn' and p.studyTurn == a.lesson.focus.k)
      panel(st, 'Try a memory lap')
      assert(a.recall and not a.recall.active and not voice.routeOnly)
      reference = a.recall.speed
      assert(seen(st, 'WHY IT MATTERS') and seen(st, 'CHECK IT'))
      panel(st)
      assert(seen(st, 'STARTS AT THE LINE'))
    elseif i == 2 then
      assert(a.recall.active and voice.routeOnly and a.recall.speed == reference)
      panel(st)
      assert(seen(st, 'MEMORY LAP') and not seen(st, 'TRY ONE CHANGE'))
    elseif i == 3 then
      assert(not a.recall and not voice.routeOnly and a.settings.voice and a.settings.brakeSound)
      local r = assert(a.recallResult)
      assert(r.answer and not r.choice and r.baseline == reference, r.note)
      assert(a.tip and a.tip.title:find('Memory lap'))
      panel(st)
      assert(seen(st, 'How did your exit feel') and not seen(st, 'Lap gap') and not seen(st, 'CHECK IT'))
      panel(st, r.answer:gsub('^%l', string.upper))
      assert(seen(st, 'GOOD READ') and seen(st, 'Lap gap') and seen(st, 'km/h'))
      Recall.answer(r, 'reveal')
      assert(r.choice == r.answer)
      panel(st, 'Close debrief')
      assert(not a.recallResult)
      local old = st.quads
      script.draw3D()
      assert(st.quads > old and a.settings.line3d and a.settings.cones and a.settings.ghostCar)
    elseif i == 5 then
      local report = a.reportData()
      local card = assert(report.study)
      checkpoint = assert(st.store[a.reference:reportPath(a.trackId, a.carId)])
      assert(checkpoint:find(card.experiment, 1, true) and checkpoint:find(card.check, 1, true))
      assert(card.k == 1 and card.id == 'slower' and card.title == 'Check the pattern')
      assert(card.observed:find('behind the reference', 1, true) and card.why:find('marker is uncertain'))
      p.studyTurn, p.studySource = 1, 'timing'
      panel(st)
      assert(seen(st, 'WHAT TO REPEAT') and not seen(st, 'TRY ONE CHANGE'))
      assert(a.session.lessonId == 'checkMarker' and a.session.lessonTurn == 1)
    end
  end,
  onFrame = function(a, st, s, lap)
    if a.recall and a.recall.active then
      assert(lap == 3 and not a.tip and not a.liveCue, 'exercise must cover exactly the next lap')
      local v = require('src/voice')
      assert(v.routeOnly and (not v.playing or v.playing.navigation))
      for _, item in ipairs(v.queue) do assert(item.navigation) end
      if v.playing then calls = calls + 1 end
      frames = frames + 1
      if frames % 31 == 0 then
        local old = st.quads
        st.texts = {}
        script.windowMain(1/60)
        script.draw3D()
        assert(st.quads == old and seen(st, 'MEMORY LAP'))
        assert(not seen(st, 'FOCUS') and not seen(st, 'brake in') and not seen(st, 'gear,'))
      end
    end
  end,
})
assert(frames > 100 and calls > 0 and checkpoint)
local study = require('src/study')
local k = app.lesson.focus.k
app.incidents:record(k, {'wheelspin'}, 4, false)
app.incidents:record(k, {'wheelspin'}, 5, false)
local signal, both = study.review(app, k)
assert(both and signal.incident and signal.count == 2 and signal.observed:find('4, 5'))
local p = require('src/panel')
p.studyTurn, p.studySource = k, nil
panel(state, 'See timing evidence')
panel(state, 'See car signals')
assert(p.studySource == 'incident')
panel(state, 'Try a memory lap')
panel(state, 'Cancel memory lap')
assert(not app.recall and app.recallResult.note:find('cancelled'))

local checked
Story.run({ store = state.store, laps = 1, windows = false, onFrame = function(a, st)
  if checked or a.state ~= 'ready' then return end
  local prior = assert(study.previous(a))
  assert(prior.k == 1 and prior.title == 'Brake marker' and prior.question)
  panel(st, 'Learn')
  assert(seen(st, 'FROM LAST SESSION') and seen(st, prior.title))
  panel(st, 'Revisit T1')
  local entry = a.history[#a.history]
  entry.lessonApex = entry.lessonApex + 1
  assert(not study.previous(a), 'never prompt at a different corner')
  checked = true
end })
assert(checked)

local function lap(v)
  return { v = { 92, v }, t = { 123, 194 }, timeMs = 90000, complete = true, valid = true }
end
local function grade(v, edit)
  local a = { track = { corners = { { name = 'T1', endCell = 2 } } }, settings = {}, best = lap(100) }
  assert(Recall.arm(a, 1))
  a.best = lap(130)
  Recall.cross(a, lap(122))
  local done = lap(v)
  Recall.cross(a, done)
  if edit then edit(done) end
  a.pendingLap = { lap = done }
  assert(not Recall.arm(a, 1))
  Recall.grade(a, done)
  return a.recallResult
end
assert(grade(98).answer == 'close' and grade(102).answer == 'close')
assert(grade(97).answer == 'slower' and grade(103).answer == 'faster')
assert(grade(120, function(l) l.valid = false end).note)
assert(grade(120, function(l) l.recall.traffic = true end).note)
assert(grade(120, function(l) l.complete = false end).note)
assert(grade(120, function(l) l.t[2] = l.t[1] end).note)
assert(grade(0/0).note and grade(nil).note)
local faster = grade(107, function(l) l.timeMs = l.timeMs + 420 end)
local numbers, why = Recall.summary(faster, true)
assert(numbers:find('mph') and why:find('slower lap'))
print('Learn passed for pit controls, one memory lap, cue restoration, grading, report and next session.')
