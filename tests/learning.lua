-- Run with luajit tests/learning.lua from the repository root.
local Learning = require('src/learning')
local function read(passes, mph)
  local r = assert(Learning.review(passes, mph))
  for _, key in ipairs({ 'id', 'title', 'observed', 'why', 'experiment', 'check' }) do
    assert(type(r[key]) == 'string' and #r[key] > 0, key)
  end
  assert(type(r.improved) == 'boolean' and r.count >= 1 and r.count <= r.total)
  return r
end
local function has(str, part)
  assert(str:find(part, 1, true), 'Expected "' .. part .. '" in "' .. str .. '"')
end

assert(Learning.review(nil) == nil and Learning.review({}) == nil)
assert(Learning.review({ { traffic = true } }) == nil)
local early = { id = 'brakeEarly', lossMs = 180, detail = { brakeDiffM = 18, exitDiffKmh = 6 } }
local clean = { id = 'ok', lossMs = 30, detail = { brakeDiffM = 8, exitDiffKmh = 2 } }
local off = { id = 'offTrack', lossMs = -2200, detail = { brakeDiffM = -40 } }

local r = read({ clean, early, clean, early, early, clean, early })
assert(r.count == 4 and r.total == 6 and r.id == 'brakeEarly' and not r.improved)
has(r.observed, '18 m earlier')
has(r.observed, '0.18 s')
has(r.experiment, '10 m later')

r = read({ early, { id = 'brakeEarly', lossMs = 81, detail = { brakeDiffM = 18 } } })
assert(not r.improved, 'a faster split does not prove a change of braking technique')
has(r.observed, 'same brake point')
has(r.observed, '0.10 s')
has(r.observed, '0.08 s behind')
has(r.experiment, 'same brake marker')
r = read({ early, early, clean })
assert(r.improved and r.id == 'brakeEarly' and r.count == 2 and r.total == 3)
has(r.observed, '10 m later')
has(r.observed, '4 km/h')
has(r.observed, '0.15 s')
has(r.experiment, 'same brake marker')
has(read({ early, clean }, true).observed, '2 mph')
assert(not read({ early, { id = 'ok', lossMs = 30 } }).improved, 'no invented change')
assert(not read({ early, { id = 'ok', lossMs = 30, detail = { brakeDiffM = 22 } } }).improved)
assert(not read({ early, { id = 'brakeEarly', lossMs = 171, detail = { brakeDiffM = 12 } } }).improved)
r = read({ { id = 'overSlow', lossMs = 820, detail = { minDiffKmh = -11, exitDiffKmh = 7 } },
  { id = 'slower', lossMs = 240, detail = { minDiffKmh = -3, exitDiffKmh = 2 } } })
assert(r.improved and r.id == 'overSlow', 'progress can precede beating the reference')
has(r.observed, '8 km/h')
has(r.observed, '5 km/h')
has(r.observed, '0.58 s')
assert(not read({ early, clean, clean }).improved, 'no cherry-picking an older miss')
assert(not read({ early, { id = 'brakeLate', lossMs = 1, detail = { brakeDiffM = -14 } } }).improved)
local sparse = read({ { id = 'brakeEarly', lossMs = 3, detail = { brakeDiffM = 0/0 } } })
assert(not sparse.observed:find('nan') and not sparse.experiment:find('later'))
has(read({ { id = 'slower', lossMs = 130 } }).observed, '0.13 s')
has(read({ { id = 'ok' } }).observed, 'no reliable time')
has(read({ { id = 'brakeEarly', value = 14 } }).observed, '14 m earlier')

r = read({ early, off })
assert(r.id == 'offTrack' and not r.improved and not r.observed:find('2.20'))
r = read({ off, clean })
assert(r.improved and r.id == 'offTrack' and not r.observed:find('gained'))
r = read({ early, { id = 'gain', lossMs = -600, detail = { offTrack = true } } })
assert(not r.improved and r.id == 'offTrack')
r = read({ early, { id = 'gain', lossMs = -900, traffic = true }, clean })
assert(r.total == 2 and r.improved)

early.reference, clean.reference = 1, 2
r = read({ early, clean })
assert(not r.improved and r.total == 1, 'never compare different references')
early.reference, early.drill, clean.drill = 2, false, true
r = read({ early, clean })
assert(not r.improved and r.total == 1, 'never compare a drill to a full segment')
early.drill = true
r = read({ early, clean })
assert(r.improved)
has(r.observed, 'to the exit')

for _, row in ipairs({
  { 'brakeLate', 'brakeDiffM', -14, '14 m later', '7 m earlier' },
  { 'noTrail', 'releaseDiffM', 18, '18 m earlier', '9 m later' },
  { 'overSlow', 'minDiffKmh', -16, '10 mph lower', '5 mph' },
  { 'gasLift', 'liftsDiff', 2, '2 more lifts', '1 fewer lift' },
  { 'throttleLate', 'throttleDiffM', 20, '20 m later', '10 m earlier' },
  { 'coast', 'coastDiffM', 30, '30 m farther', '15 m less' },
  { 'busyHands', 'reversalDiff', 4, '4 more corrections', '2 fewer corrections' },
  { 'tooMuchLock', 'lockDiffPct', 50, '50% greater', '17%' },
  { 'wide', 'wideM', 4, '4 m wider', '2 m closer' },
  { 'exitSlow', 'exitDiffKmh', 16, '10 mph slower', '5 mph' },
}) do
  local p = { id = row[1], lossMs = 400, detail = { [row[2]] = row[3] } }
  local q = { id = 'ok', lossMs = 10, detail = { [row[2]] = row[3] / 2 } }
  has(read({ p }, true).observed, row[4])
  r = read({ p, q }, true)
  assert(r.improved and r.id == row[1])
  has(r.observed, row[5])
end
has(read({ { id = 'noBrake', lossMs = 300 } }).observed, 'where the reference did not')
print('Learning reviews passed for all diagnoses, gains, recovery, units and comparison boundaries.')
