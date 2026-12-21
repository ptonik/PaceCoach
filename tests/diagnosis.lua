-- Real recorded samples, both UI paths and a persisted score across visits.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story = require('story')
local function clone(t)
  local out = {}
  for k, v in pairs(t) do out[k] = v end
  return out
end
local function has(s, needle) return s:find(needle, 1, true) ~= nil end
for _, remove in ipairs({{}, {'ui.getCursor', 'ui.offsetCursorY', 'ui.textColored'}}) do
  local a, state = Story.run{laps = 1, windows = false, learn = false, fake = {remove = remove}}
  local D, Panel = require('src/diagnosis'), require('src/diagnosis_panel')
  local lap = a.recorder.prev
  assert(lap.complete and lap.quality == 'clean' and lap.turns[7])
  local d = D.new(a)
  a.car.speedKmh, a.diagnosis = 0, d
  local nav, selected
  local function draw(click, w)
    state.texts, state.click = {}, click
    Panel.draw(a, w or 420, function(tab, k) nav, selected = tab, k end)
    assert(not state.click, click)
    return table.concat(state.texts, ' ')
  end
  local function ask(from)
    local r = clone(from or lap)
    d:finish(a, r)
    return assert(d.pending), r
  end
  local function answer(q, right)
    for _, opt in ipairs(q.options) do
      if (opt.id == q.answer) == right then return opt end
    end
    error('a choice is missing')
  end
  for _, w in ipairs({300, 420, 560, 900}) do
    local q, attempt = ask()
    assert(q.k == 7 and q.loss > 900 and #q.rows == 3)
    for _, r in ipairs(q.rows) do assert(r.k ~= 1, 'timing-line segment included') end
    local prompt = draw(nil, w)
    assert(has(prompt, 'Where did you lose') and not has(prompt, '0.934') and not has(prompt, q.proof))
    assert(not d:pickSignal(q.answer) and not d:pickTurn(999))
    draw('T7', w)
    assert(d.pending and not d.result and not d:pickTurn(2))
    prompt = draw(nil, w)
    assert(has(prompt, 'What happened') and not has(prompt, q.proof) and not has(prompt, '0.934'))
    assert(not d:pickSignal('invented'))
    draw(answer(q, true).label, w)
    local result = draw(nil, w)
    assert(d.result == q and not d.pending and q.turnHit and q.signalHit)
    assert(has(result, '0.934') and has(result, 'You felt both.'))
    local n = d.stats.attempts
    assert(not d:pickSignal(q.answer) and d.stats.attempts == n)
    draw('Study T7', w)
    assert(nav == 'Learn' and selected == 7 and not d.result)
    d:finish(a, attempt)
    assert(not d.pending, 'same lap submitted twice')
  end
  assert(d.stats.attempts == 4 and d.stats.correct == 4)
  ask()
  draw('Not sure')
  draw('Not sure')
  assert(d.stats.attempts == 5 and d.stats.correct == 4 and d.stats.unsure == 1)
  draw('Continue to debrief')
  local q = ask()
  draw('T2')
  draw(answer(q, true).label)
  assert(d.stats.signalHits == 5 and d.stats.turnHits == 4 and d.stats.correct == 4)
  ask()
  draw('T7')
  draw(answer(d.pending, false).label)
  assert(d.stats.signalHits == 5 and d.stats.turnHits == 5 and d.stats.correct == 4)
  ask()
  draw('Skip to debrief')
  assert(not d.pending and not d.result and d.stats.attempts == 7)
  local solo = clone(lap)
  solo.turns, solo.help = {}, 'solo'
  for k, r in pairs(lap.turns) do solo.turns[k] = clone(r) solo.turns[k].help = 'solo' end
  for i = 1, 12 do
    q = ask(solo)
    d:pickTurn(q.k)
    d:pickSignal(q.answer)
  end
  assert(d.stats.solo == 12 and d.stats.soloCorrect == 12 and d.stats.recent == 10 and d.stats.recentCorrect == 10)
  assert(d.saved and state.store[d.path])
  d:reset(a)
  assert(not d.pending and not d.result and d.stats.attempts == 19)
  local saved = D.new(a)
  assert(saved:summary() == d:summary() and saved.stats.correct == 16)
  a.settings.mph = true
  a.coachPlan.lap.pedals = 'derived'
  q = ask()
  assert(q.answer ~= 'early' and q.answer ~= 'late' and q.answer ~= 'power')
  for _, opt in ipairs(q.options) do assert(not has(opt.label, 'km/h')) end
  a.car.speedKmh = 40
  assert(has(draw(), 'parked'))
  a.car.speedKmh = 0
  local original = a.coachPlan
  local best = a.best
  a.coachPlan, a.best = {lap = {source = 'limit'}}, nil
  d:finish(a, clone(lap))
  assert(not d.pending and not d.result)
  a.best = original.lap
  assert(ask().reference == 'your best lap')
  a.coachPlan, a.best = original, best
  for _, key in ipairs({'mixed', 'traffic', 'requested', 'profileTest', 'plateau', 'recall'}) do
    ask()
    local bad = clone(lap) bad[key] = true
    d:finish(a, bad)
    assert(not d.pending, key)
  end
  for _, key in ipairs({'valid', 'complete'}) do
    local bad = clone(lap) bad[key] = false
    d:finish(a, bad)
    assert(not d.pending, key)
  end
  for _, key in ipairs({'profile', 'school', 'plateau'}) do
    local old = a[key]
    a[key] = {active = {}}
    d:finish(a, clone(lap))
    assert(not d.pending)
    a[key] = old
  end
  local tie = clone(lap)
  tie.t = clone(lap.t)
  local seg = a.segs[7]
  local target = original.lap.t
  local offset = (tie.t[seg.to] - tie.t[seg.from])-(target[seg.to] - target[seg.from]) - 830
  for j = seg.from, seg.to do
    tie.t[j] = tie.t[j] - offset * (j - seg.from) / (seg.to - seg.from)
  end
  d:finish(a, tie)
  assert(not d.pending, 'close loss was scored')
  local patch = clone(lap)
  patch.t = clone(lap.t)
  patch.t[seg.from] = patch.t[seg.from - 1]
  assert(ask(patch).k ~= 7, 'patched timestamp qualified')
  state.store[d.path] = 'corrupt'
  d = D.new(a)
  q = ask()
  d:pickTurn(q.k) d:pickSignal(q.answer)
  assert(d.readOnly and state.store[d.path] == 'corrupt')
end
print('Self-diagnosis passed for hidden answers, measured evidence, timing integrity, scoring, skips and recovery.')
