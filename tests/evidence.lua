-- Run with luajit tests/evidence.lua from the repository root.
local Evidence, Learning = require('src/evidence'), require('src/learning')
local Coach, Lesson = require('src/coach'), require('src/lesson')
local cfg = require('src/config')

local function miss()
  return { id = 'brakeEarly', reference = 1, exitMs = 390, lossMs = 600, value = 35,
    detail = { measured = true, approachKmh = 190, context = 'dry', entryKmh = 199,
      brakeDiffM = 35, brakeRelM = -130, minDiffKmh = -5, exitKmh = 100, exitDiffKmh = 5,
      throttleRelM = 25, wideM = 0, brakeDurationMs = 1800 } }
end
local function attempt()
  local p = miss()
  p.id, p.exitMs, p.lossMs, p.value = 'ok', 30, 45, nil
  p.detail.brakeDiffM, p.detail.brakeRelM, p.detail.exitKmh = 5, -100, 105
  p.detail.entryKmh, p.detail.minDiffKmh, p.detail.exitDiffKmh = 208, -1, 0
  return p
end
local before, now = miss(), attempt()
local proof = Evidence.compare(before, now, 'brakeEarly')
assert(proof.verified and proof.status == 'supported' and proof.gainMs == 555 and proof.exitGainMs == 360)
assert(Evidence.chain(before, true):find('Exit %-3 mph') and Evidence.chain(before):find('Straight %+0.21 s'))
local review = Learning.review({ before, now })
assert(review.improved and review.confidence == 'supported')
assert(Evidence.matches(before, now), 'changed brake onset does not change the fixed comparison point')
for _, case in ipairs({
  { 'mismatch', function(p) p.detail.approachKmh = 196 end },
  { 'mismatch', function(p) p.detail.context = 'wet' end },
  { 'mismatch', function(p) p.detail.approachKmh = nil end },
  { 'mismatch', function(p) p.reference = 2 end },
  { 'mismatch', function(p) p.id = 'offTrack' end },
  { 'mismatch', function(p) p.traffic = true end },
  { 'missing', function(p) p.detail.brakeClipped = true end },
  { 'missing', function(p) p.detail.exitKmh = 0/0 end },
  { 'missing', function(p) p.exitMs = nil end },
  { 'missing', function(p) p.missingFinish = true end },
  { 'unchanged', function(p) p.detail.brakeDiffM = 35 end },
  { 'tradeoff', function(p) p.lossMs = 560 end },
  { 'tradeoff', function(p) p.exitMs = 470 end },
  { 'tradeoff', function(p) p.detail.exitKmh = 98 end },
  { 'mixed', function(p) p.detail.throttleRelM = 5 end },
  { 'drill', function(p) p.drill = true end },
}) do
  local p = attempt()
  case[2](p)
  local check = Evidence.compare(before, p, before.id)
  assert(check.status == case[1] and not check.verified, check.status)
  assert(not Learning.review({before, p}).improved, 'credit given for ' .. check.status)
end

-- More speed alone is not evidence that the driver's technique changed.
local a, b = miss(), attempt()
b.detail.brakeRelM = a.detail.brakeRelM
assert(not Evidence.compare(a, b, 'overSlow').verified)
b.detail.brakeDurationMs = 1650
assert(Evidence.compare(a, b, 'overSlow').verified)
local function session(edit)
  local lesson = Lesson.new(1, cfg.lesson)
  local first = miss()
  lesson:record(1, first, first.detail)
  lesson:settle(1, 10600, first.lossMs, true)
  assert(lesson:choose().id == first.id)
  local done, verdict
  for i = 1, 2 do
    local p = attempt()
    if edit then edit(p, i) end
    verdict = lesson:record(1, p, p.detail)
    done = lesson:settle(1, 10000 + p.lossMs, p.lossMs, true)
  end
  return done, verdict, lesson
end
local win, v, lesson = session()
assert(win.verified and v.evidence.verified and #lesson.fixed == 1)
local parked, provisional, noChange = session(function(p)
  p.detail.brakeDiffM, p.detail.brakeRelM = 35, -130
end)
assert(parked.provisional and parked.kind == 'parked' and provisional.provisional and #noChange.fixed == 0)
local one, _, partial = session(function(p, i) if i == 1 then p.detail.context = 'wet' end end)
assert(not one and #partial.fixed == 0 and partial.focus.verifiedStreak == 1)
local repeatOnly = session(function(p) p.drill = true end)
assert(repeatOnly.provisional and repeatOnly.why:find('straight'))

-- A late pickup explains the test to try when time disappears downstream,
-- even when the brake marker differed on the same pass.
local ref = { timeMs = 5500, brakeRelM = -85, throttleRelM = 5, exitKmh = 120,
  minKmh = 80, coastM = 0, lifts = 0, peakBrake = 1 }
local got = { timeMs = 5450, brakeRelM = -105, throttleRelM = 25, exitKmh = 104,
  minKmh = 79, entryKmh = 164, approachKmh = 156, brakeEndRelM = 2, brakeDurationMs = 920,
  coastM = 26, lifts = 0, peakBrake = .95, peakSteer = 75, steerReversals = 2 }
local r = Coach.judge(ref, got, {lossMs = 210}, cfg.coach)
assert(r.id == 'throttleLate' and r.value == 20)
ref.turnInMs, ref.apexMs = 2200, 4100
got.turnInMs, got.apexMs, got.timeMs = 2090, 4130, 5700
assert(Coach.judge(ref, got, {}, cfg.coach).id == 'throttleLate')
local d = Coach.detail(ref, got, {gamepad = true})
local phases = Evidence.chain({ detail = d, exitMs = 200, lossMs = 300 })
assert(phases:find('To turn-in -0.11 s',1,true) and phases:find('To apex +0.14 s',1,true))
assert(phases:find('To exit +0.17 s',1,true) and phases:find('Straight +0.10 s',1,true))
assert(not d.peakSteer and not d.steerReversals)
for _, field in ipairs({'approachKmh','entryKmh','exitKmh','brakeRelM','brakeEndRelM','throttleRelM',
    'minKmh','lifts','peakBrake','coastM','brakeDurationMs'}) do assert(d[field] == got[field], field) end
assert(Coach.detail(ref, got).steerReversals == 2)
print('Intervention evidence passed for entry matching, timing, cue hypotheses, uncertainty and repeat confirmation.')
