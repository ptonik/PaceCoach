-- Real elapsed time between the two ends of a corner segment. No target
-- lap is involved. Persist the cell pair so a revised track map cannot
-- accidentally compare two different stretches labelled with the same turn.
local U = require('src/util')
local maxCells = require('src/config').grid.maxCells
local Split = {}
local MAX_BYTES, MAX_MS = 4096, 86400000
local MIN_CHANGE_MS = 80

local function key(seg, n)
  local a, b = seg.from, seg.to
  if type(a) ~= 'number' or type(b) ~= 'number' or a < 1 or b > n or a >= b
      or a % 1 ~= 0 or b % 1 ~= 0 or (seg.cells and seg.cells ~= b - a) then return nil end
  return a .. '.' .. b
end

local function elapsed(t, a, b, n)
  -- Recorder fills a missing cell with the timestamp of its predecessor.
  -- Include the sample before the start in the check to catch a patched
  -- first endpoint. A segment straddling the timing line has no single lap.
  local last = t[a == 1 and n or a - 1]
  if type(last) ~= 'number' or not (last >= 0 and last <= MAX_MS) then return end
  for i = a, b do
    local stamp = t[i]
    if type(stamp) ~= 'number' or not (stamp >= 0 and stamp <= MAX_MS) then return end
    if i == 1 then
      if stamp >= last then return end
    elseif stamp <= last then return end
    last = stamp
  end
  return U.round(last - t[a])
end

-- One optional token, e.g. 103.274.3125,274.613.5894. Times are integer ms.
function Split.capture(lap, segs)
  if not lap or not segs or type(lap.t) ~= 'table' or lap.invalid or lap.valid == false
      or lap.complete == false or lap.traffic or lap.mixed then return nil end
  local n = lap.n or #lap.t
  local parts, bytes = {}, 0
  for _, seg in ipairs(segs) do
    local id = key(seg, math.min(n, maxCells))
    local ms = id and elapsed(lap.t, seg.from, seg.to, n)
    if ms and ms > 0 and (not lap.timeMs or ms <= lap.timeMs) then
      local item = id .. '.' .. ms
      bytes = bytes + #item + (#parts > 0 and 1 or 0)
      if bytes > MAX_BYTES then break end
      parts[#parts + 1] = item
    end
  end
  return #parts > 0 and table.concat(parts, ',') or nil
end

local function decode(row)
  local token = row.splits
  if type(token) ~= 'string' or #token == 0 or #token > MAX_BYTES then return nil end
  local data, sum, count = {}, 0, 0
  for item in (token .. ','):gmatch('([^,]*),') do
    local a, b, ms = item:match('^(%d+)%.(%d+)%.(%d+)$')
    if not ms then return nil end
    local id = a .. '.' .. b
    a, b, ms = tonumber(a), tonumber(b), tonumber(ms)
    if data[id] or a < 1 or b > maxCells or a >= b or ms < 1 or ms > MAX_MS then return nil end
    data[id], sum, count = ms, sum + ms, count + 1
  end
  -- Disjoint segments cannot take longer than the lap, apart from
  -- independent rounding of the split and lap timestamps.
  if row.timeMs and sum > row.timeMs + (count + 1) * 0.5 then return nil end
  return data
end

local function median(group, id)
  local a, b, c = group[1][id], group[2][id], group[3][id]
  if not (a and b and c) then return nil end
  return a + b + c - math.min(a,b,c) - math.max(a,b,c)
end

function Split.review(rows, segs)
  if not rows or not segs then return nil end
  -- Match Support.statsFor exactly. Pick the two groups *before* looking
  -- at split availability. A missing recording never promotes an older lap.
  local solo, guided = {}, {}
  for i = #rows, 1, -1 do
    local row = rows[i]
    if row.quality == 'clean' then
      if row.help == 'solo' then solo[#solo + 1] = row
      elseif row.help == 'guided' and #guided < 3 then guided[#guided + 1] = row end
    end
    if #solo == 6 then break end
  end
  local prior = #solo == 6
  if #solo < 3 or (not prior and #guided < 3) then return nil end
  local current, baseline = {}, {}
  for i = 1, 3 do
    current[i] = decode(solo[i])
    baseline[i] = decode(prior and solo[i + 3] or guided[i])
    if not current[i] or not baseline[i] then return nil end
  end

  local loss, gain
  for k, seg in ipairs(segs) do
    local id = key(seg, maxCells)
    if id then
      local now, before = median(current, id), median(baseline, id)
      if now and before then
        local d = now - before
        if d >= MIN_CHANGE_MS and (not loss or d > loss.deltaMs) then
          loss = { k = k, baselineMs = before, nowMs = now, deltaMs = d }
        elseif d <= -MIN_CHANGE_MS and (not gain or d < gain.deltaMs) then
          gain = { k = k, baselineMs = before, nowMs = now, deltaMs = d }
        end
      end
    end
  end

  local best = loss or gain
  if not best then return nil end
  best.against = prior and 'solo' or 'guided'
  best.text = string.format('The median T%d split on your last three clean Solo laps was %.2f s %s than on %s.',
    best.k, math.abs(best.deltaMs) / 1000, loss and 'slower' or 'faster',
    prior and 'the previous three' or 'your last three clean Guided laps')
  return best
end

return Split
