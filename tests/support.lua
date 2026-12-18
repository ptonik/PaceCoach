-- Assistance policy, longitudinal comparisons, exclusions and persistence.
local Support = require('src/support')
local cfg = require('src/config').support
local s = Support.new()
local function lap(ms, why, traffic, memory, repeatOn)
  local r = { timeMs = ms, complete = true, valid = not why, invalid = why, traffic = traffic }
  s:startLap(r, memory, repeatOn)
  s:finish(r)
  return r
end
local function roundTrip()
  local data = s:encode('spa', 'gt3', 3000)
  local restored = Support.load(data, 'spa', 'gt3', 3000)
  assert(restored:encode('spa', 'gt3', 3000) == data)
  return restored, data
end
assert(s.mode == 'guided' and s.next == 'guided')
lap(90000)
lap(90000)
assert(lap(88000, nil, true).quality == 'traffic')
assert(lap(87000, nil, false, true).help == 'memory')
assert(lap(88000, nil, false, false, true).quality == 'skip')
assert(s.next == 'guided' and s.good == 2)
lap(92000)
assert(s.good == 0, 'slow and clean does not fade coaching')
lap(90000)
lap(90000)
s = roundTrip()
lap(90000)
assert(s.mode == 'guided' and s.next == 'light', 'the change waits for the line')
for _, nextMode in ipairs({ 'route', 'solo' }) do
  for i = 1, 3 do lap(90000) end
  assert(s.next == nextMode and s.mode ~= s.next)
end
s = roundTrip()
assert(s.mode == 'solo')
lap(92160) -- 2.4% is still inside the restore threshold
assert(s.misses == 0)
lap(92161)
assert(s.misses == 1)
lap(90000)
assert(s.misses == 0)
lap(87500, 'cut')
assert(s.next == 'solo')
assert(lap(90000, 'cut', true).quality == 'traffic')
assert(lap(90000, 'pit').quality == 'skip')
assert(lap(90000, 'jump').quality == 'skip')
assert(lap(90000, 'drill').quality == 'skip')
assert(s.stats.attempts == 4 and s.stats.clean == 3 and s.stats.soloMs == 92160)
lap(93000)
assert(s.next == 'route' and s.mode == 'solo', 'restore only one step')
lap(93000)
assert(s.next == 'route')
lap(89999)
assert(s.misses == 0)
s:select('solo')
assert(s.next == 'solo' and s.mode == 'route')
lap(89000, 'cut')
lap(89000, 'cut')
assert(s.next == 'solo' and s.earned == 'route', 'explicit Solo keeps the earned level')
local back, data = roundTrip()
assert(back.mode == 'route' and back.choice == 'auto', 'manual choice expires after the session')
s:select('guided')
assert(lap(89000).help == 'guided')
s:select('auto')
assert(s.next == 'route')
for _, key in ipairs({ {'spa','other',3000}, {'other','gt3',3000}, {'spa','gt3',123} }) do
  assert(#Support.load(data, unpack(key)).rows == 0)
end
for _, bad in ipairs({data:sub(1, -3), data:gsub('solo', 'fake'), data:gsub('clean', 'clean!'), 'garbage'}) do
  assert(#Support.load(bad, 'spa','gt3',3000).rows == 0)
end
s = Support.new()
for _, ms in ipairs({ 85000, 86000, 87000 }) do lap(ms) end
s:select('solo')
for _, ms in ipairs({ 84000, 91000, 90000 }) do lap(ms) end
lap(93000, 'offtrack')
lap(97000, nil, true)
lap(80000, nil, false, true)
lap(89000)
lap(88200)
assert(s.stats.previousMs == nil, 'two windows cannot share a lap')
lap(88000)
local t = s.stats
assert(t.soloMs == 88200 and t.previousMs == 90000 and t.guidedMs == 86000)
assert(t.spreadMs == 1000 and t.previousSpreadMs == 7000)
assert(t.attempts == 7 and t.clean == 6)
for i = 1, 64 do lap(90500) end
s = roundTrip()
assert(#s.rows == cfg.keep and s.stats.attempts == 10 and s.stats.clean == 10 and not s.stats.guidedMs)
print('Support passed for adaptive levels, manual choices, exclusions, storage, medians and recovery.')
