-- No reference lap, timing data or game API required.
--   luajit tests/incidents.lua
local here = (arg and arg[0] or ''):match('^(.*)/[^/]*$') or '.'
package.path = here .. '/../?.lua;' .. package.path
local Incidents = require('src/incidents')
local Mistakes = require('src/mistakes')

local log = Incidents.new()
log:record(nil, { 'spin' }, 1)
log:record(1, { 'lockup' }, 1, true)
log:record(1, { 'unknown' }, 1)
assert(not log:review(nil, 1), 'ignore traffic, unlocated and unknown signals')

local events = { 'spin', 'offtrack', 'spin' }
log:record(2, events, 1)
log:record(2, events, 1)
events[1], events[2], events[3] = 'coast', nil, nil
log:record(2, events, 2)
log:record(2, { 'spin' }, 3, true)
local c = log:review(2, 3)
assert(c.id == 'spin' and c.count == 1 and c.total == 2, 'distinct laps, even after events are reused')
assert(c.observed:find('lap 1%.') and c.improved == false, 'a quiet lap does not prove a fix')
assert(not log:review(1, 3), 'do not borrow evidence from another turn')

log:record(7, { 'wheelspin' }, 1)
log:record(7, { 'wheelspin' }, 4)
log:record(7, { 'wheelspin' }, 4)
c = log:review(nil, 4)
assert(c.k == 7 and c.count == 2 and c.total == 2 and c.observed:find('1, 4'), 'prioritise a recurring signal')
log:record(5, { 'lockup' }, 3)
log:record(5, { 'lockup' }, 4)
assert(log:review(nil, 4).k == 5, 'detector priority breaks a tie')
assert(log:review(7, 6).count == 1, 'lap one dropped from the window')
assert(not log:review(nil, 9), 'stale signals expire even when no events arrive')

for i = 1, 100 do
  log:record(3, { 'coast' }, i)
end
log:record(3, { 'offtrack' }, 100)
assert(log:review(3, 100).id == 'offtrack', 'keep the car on track before optimising pace')
assert(log:review(3, 100).total == 5, 'bound the window on long stints')

for _, id in ipairs(Mistakes.PRIORITY) do
  local session = Incidents.new()
  session:record(1, { id }, 1)
  local card = session:review(nil, 1)
  assert(card and card.incident and card.id == id and card.k == 1, 'missing lesson for ' .. id)
  for _, key in ipairs({ 'title', 'observed', 'why', 'experiment', 'check' }) do
    assert(card[key] and #card[key] > 0 and #card[key] <= 80, id .. ' / ' .. key)
  end
end
print('Incident review passed for ' .. #Mistakes.PRIORITY .. ' signals, traffic, repeats, priority and lap expiry.')
