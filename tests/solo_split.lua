-- Run with luajit tests/solo_split.lua from the repository root.
local Split = require('src/solo_split')
local segs = { { from = 8, to = 2 }, { from = 2, to = 4 }, { from = 4, to = 6 }, { from = 6, to = 8 } }
local function lap(a, b, c)
  local t = { 0, 1000 }
  for _, dt in ipairs({ a, b, c }) do
    local prev = t[#t]
    t[#t + 1], t[#t + 2] = prev + dt/2, prev + dt
  end
  return { t = t, n = #t, timeMs = t[#t] + 1000, valid = true, complete = true }
end

local function capture(a, b, c) return assert(Split.capture(lap(a, b, c), segs)) end
local token = capture(10000, 8000, 7000)
assert(token == '2.4.10000,4.6.8000,6.8.7000', token)
assert(not Split.capture(nil, segs))
for _, stamp in ipairs({ 1000, 6000, 0/0, math.huge }) do
  local bad = lap(10000, 8000, 7000)
  bad.t[4] = stamp
  assert(Split.capture(bad, segs) == '6.8.7000', 'patched or invalid shared endpoint')
end
local partial = lap(10000, 8000, 7000)
partial.t[3] = nil
assert(Split.capture(partial, segs) == '6.8.7000')
partial.traffic = true
assert(not Split.capture(partial, segs))
local grid = lap(10000, 8000, 7000)
assert(Split.capture(grid, { { from = 1, to = 4 } }) == '1.4.11000')
grid.t[1] = grid.t[8]
assert(not Split.capture(grid, { { from = 1, to = 4 } }))

local rows = {}
local function add(mode, splits, quality)
  rows[#rows + 1] = { help = mode, quality = quality or 'clean', timeMs = 60000, splits = splits }
end
for _ = 1, 3 do add('guided', token) end
add('solo', capture(10100, 8200, 6400))
add('solo', capture(10090, 8210, 6500))
add('solo', nil, 'traffic')
add('solo', token, 'invalid')
add('light', token)
assert(not Split.review(rows, segs), 'two clean Solo laps are not a window')
add('solo', capture(15000, 9800, 6600))
local r = assert(Split.review(rows, segs))
assert(r.k == 3 and r.against == 'guided' and r.baselineMs == 8000 and r.nowMs == 8210 and r.deltaMs == 210)
assert(r.text:find('0.21 s slower', 1, true) and r.text:find('Guided'))
assert(Split.review(rows, { { from = 2, to = 5 } }) == nil, 'the split identity must match')
local missing = { { from = 2, to = 4 }, { from = 6, to = 8 } }
rows[#rows].splits = Split.capture(lap(15000, 9800, 6600), missing)
assert(Split.review(rows, segs).k == 2, 'missing split only excludes its own turn')
rows[#rows].splits = capture(15000, 9800, 6600)

for _ = 1, 3 do add('solo', capture(10179, 8000, 6200)) end
r = assert(Split.review(rows, segs))
assert(r.against == 'solo' and r.k == 4 and r.deltaMs == -300 and r.text:find('faster'))
for i = #rows - 2, #rows do rows[i].splits = capture(10179, 8131, 6579) end
assert(not Split.review(rows, segs), 'ignore changes under 80 ms')
for i = #rows - 2, #rows do rows[i].splits = capture(10180, 8130, 6500) end
assert(Split.review(rows, segs).deltaMs == 80, 'a slowdown takes precedence over an equal gain')

table.insert(rows, 1, { help = 'solo', quality = 'clean', splits = token, timeMs = 60000 })
rows[5].splits = nil
assert(not Split.review(rows, segs), 'never substitute an older Solo lap or fall back to Guided')
for _, corrupt in ipairs({ 'a', '2.4.2000,', '2.4.2000,2.4.1000', '2.4.80000', string.rep('1', 4097) }) do
  rows[5].splits = corrupt
  assert(not Split.review(rows, segs))
end

local many, dense = {}, { t = {}, n = 2000 }
for i = 1, dense.n do
  dense.t[i] = (i - 1) * 50
  if i > 1 then many[#many+1] = { from = i-1, to = i } end
end
local long = assert(Split.capture(dense, many))
assert(#long <= 4096 and long:match('^[%d.,]+$') and not long:match(',$'))
print('Solo split selection, matched medians, grid integrity and storage boundaries passed.')
