-- Assistance is earned locally. A stable lap is a useful pace check, but
-- tells us nothing about the particular corner a driver keeps getting wrong.
local cfg = require('src/config').fade
local U = require('src/util')
local Fade = {}
Fade.__index = Fade
local levels = { 'guided', 'light', 'route', 'solo' }
local function fresh() return { level=1, good=0, misses=0, independent=0 } end
local function key(app)
  return string.format('PACECOACH-CORNERS 1\n%s\n%s\n%d\n',app.trackId,app.carId,app.n)
end

function Fade.new(app, data)
  local self = setmetatable({ turns={}, key=key(app), owner={}, count=#app.track.corners }, Fade)
  if type(data) ~= 'string' or #data > 64000 then data = '' end
  data = data:gsub('\r\n','\n')
  local matches = data:sub(1,#self.key) == self.key
  local known = {}
  if matches then
    for line in data:sub(#self.key+1):gmatch('[^\n]+') do
      local k, a, dir, l, g, m, n = line:match('^(%d+) (%d+) (%a+) ([1-4]) ([01]) ([01]) (%d+)$')
      if k then
        local c = app.track.corners[tonumber(k)]
        if c and c.apexCell == tonumber(a) and c.dir == dir then
          known[c.index] = {level=tonumber(l),good=tonumber(g),misses=tonumber(m),independent=math.min(99,tonumber(n))}
        end
      end
    end
  end
  for k, seg in ipairs(app.segs) do
    self.turns[k] = known[k] or fresh()
    for j = 0, seg.cells - 1 do self.owner[U.wrapIndex(seg.from+j,app.n)] = k end
  end
  -- A pre-0.13 pace-only promotion cannot count as a skill check.
  self.loaded = next(known) ~= nil
  return self
end

function Fade:encode(track)
  local parts = {self.key}
  for k,c in ipairs(track.corners) do
    local x = self.turns[k]
    parts[#parts+1] = string.format('%d %d %s %d %d %d %d\n', k,c.apexCell,c.dir,x.level,x.good,x.misses,x.independent)
  end
  return table.concat(parts)
end

-- Freeze the plan before any cue for this lap. An imperfect turn keeps
-- full assistance, even as the quieter parts of the lap become routine.
local letter = {guided='G',light='L',route='R',solo='S',memory='M'}
local read = {G='guided',L='light',R='route',S='solo',M='memory'}
function Fade:plan(lap, map, warmup)
  local choices, keys, allQuiet = {}, {}, true
  for k,x in ipairs(self.turns) do
    local m = lap.help
    if map and #map == self.count then
      m = read[map:sub(k,k)] or 'guided'
    elseif lap.adaptive and m ~= 'solo' and not warmup then
      local l = x.level
      if x.misses > 0 then l = math.max(1,l-1) end
      m = levels[l]
    end
    if m == 'adaptive' then m = 'guided' end
    choices[k], keys[k] = m, letter[m]
    allQuiet = allQuiet and m == 'solo'
  end
  if lap.adaptive and lap.help ~= 'solo' and allQuiet and self.count > 0 then
    -- Keep one route reminder through the final qualifying lap.
    local k = self.lastHard or 1
    choices[k], keys[k] = 'route','R'
  end
  lap.turnPlan, lap.helpMap = choices, table.concat(keys)
  lap.varied = lap.helpMap ~= string.rep(letter[lap.help] or '?', self.count)
  self.assist = nil
end

function Fade:mode(lap,k)
  if k and self.assist == k then return 'guided' end
  if lap.help == 'solo' or lap.help == 'memory' then return lap.help end
  return (lap.turnPlan and lap.turnPlan[k]) or lap.help or 'guided'
end

-- Has the driver shown a clean pass on target here, without losing it since?
-- Quiet radio waits for this, so a turn still being learned keeps every call.
function Fade:earned(k)
  local x = k and self.turns[k]
  return x ~= nil and x.misses == 0 and (x.good > 0 or x.level > 1)
end

function Fade:request(lap,k)
  if not self.turns[k] or lap.help == 'memory' then return end
  self.assist, lap.mixed, lap.requested = k, true, k
  if lap.turnPlan then lap.turnPlan[k] = 'guided' end
  if lap.helpMap then lap.helpMap = lap.helpMap:sub(1,k-1)..'G'..lap.helpMap:sub(k+1) end
  if lap.adaptive then self.turns[k] = fresh() end
  return true
end

local function solid(r)
  if not r or not r.valid or r.traffic or r.id == 'offTrack' or not r.lossMs or not r.exitMs then return false end
  if (r.lossMs > cfg.maxGapMs or r.exitMs > cfg.maxGapMs) then return false end
  if r.evidence and (r.evidence.status == 'tradeoff' or r.evidence.status == 'mismatch') then return false end
  return r.id == 'ok' or r.id == 'gain' or r.id == 'slower' or (r.evidence and r.evidence.verified == true)
end

function Fade:finish(lap)
  local vote = lap.adaptive and not lap.mixed and not lap.traffic and lap.valid and lap.complete
  local ready, worst, maxGap = true, nil, -1
  for k,x in ipairs(self.turns) do
    -- A segment crossing the timing line can keep help on, but is never
    -- credited to a one-lap assessment unless both sides had equal help.
    local r = lap.turns and lap.turns[k] or lap.boundary and lap.boundary[k]
    if vote and r and not r.traffic then
      local good = solid(r)
      if good and not r.mixed then
        x.misses = 0
        if r.help == 'solo' then x.independent = math.min(99,x.independent + 1) end
        x.good = x.good+1
        if x.good >= cfg.passes then
          x.good,x.level = 0, math.min(4,x.level+1)
        end
      elseif not good then
        x.good,x.independent,x.misses = 0,0,x.misses+1
        if x.misses >= cfg.misses then
          x.level,x.misses = math.max(1,x.level-1),0
        end
      end
    end
    if x.level < 2 or x.misses > 0 or not solid(r) then
      ready = false
      local gap = r and math.max(r.lossMs or 0,r.exitMs or 0) or 0
      if gap > maxGap then worst,maxGap = k,gap end
    end
  end
  lap.skillsReady, lap.reviewTurn = self.count > 0 and ready, worst
  -- Demote after repeated local setbacks even if the rest of the track
  -- made the total lap time look fine.
  lap.needsHelp = lap.help == 'solo' and worst and maxGap >= cfg.setbackMs
  self.worst = worst
  if worst then self.lastHard = worst end
end

function Fade:label(k)
  local t = self.turns[k]
  if not t then return 'No data' end
  if t.independent >= 2 and t.level == 4 then return 'Held solo' end
  if t.level == 4 then return 'Quiet check' end
  return ({'Guided','Light','Route'})[t.level]
end
return Fade
