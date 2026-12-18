-- Assistance changes at the timing line, never part-way through a turn.
-- Keep the earned level separate from a manual choice or a Memory Lap.
-- A completed lap carries its original mode through the game's delayed verdict.
local U = require('src/util')
local config = require('src/config')
local Split = require('src/solo_split')
local cfg = config.support
local Support = {}
Support.__index = Support
local levels = { 'guided', 'light', 'route', 'solo' }
local index = { guided = 1, light = 2, route = 3, solo = 4 }
local quality = { clean = true, invalid = true, traffic = true, skip = true }
Support.names = { adaptive = 'Adaptive', guided = 'Guided', light = 'Light', route = 'Route', solo = 'Solo', memory = 'Memory' }

local function window(t, offset)
  local a, b, c = t[offset + 1], t[offset + 2], t[offset + 3]
  if not c then return nil end
  local lo, hi = math.min(a,b,c), math.max(a,b,c)
  return a + b + c - lo - hi, hi - lo
end

-- Compare independent driving with independent driving FIRST. The Guided
-- comparison is context, not a claim about what caused a change in pace.
function Support.statsFor(rows)
  local solo, guided = {}, {}
  local s = { attempts = 0, clean = 0 }
  for i = #rows, 1, -1 do
    local r = rows[i]
    if r.help == 'solo' then
      if r.quality == 'clean' then solo[#solo + 1] = r.timeMs end
      if s.attempts < cfg.attempts and (r.quality == 'clean' or r.quality == 'invalid') then
        s.attempts = s.attempts + 1
        if r.quality == 'clean' then s.clean = s.clean + 1 end
      end
    elseif r.help == 'guided' and r.quality == 'clean' then
      guided[#guided + 1] = r.timeMs
    end
  end
  s.soloN, s.guidedN = #solo, #guided
  s.soloMs, s.spreadMs = window(solo, 0)
  s.previousMs, s.previousSpreadMs = window(solo, 3)
  s.guidedMs = window(guided, 0)
  return s
end

-- Fastest three-lap median in the last nine clear laps. An isolated
-- outlier cannot set the bar. The rolling window adapts to changed grip.
local function pace(rows)
  local times, best = {}, nil
  for i = #rows, 1, -1 do
    local r = rows[i]
    if (index[r.help] or r.help == 'adaptive') and r.quality == 'clean' then
      times[#times+1] = r.timeMs
      if #times >= 3 then
        local median = window(times, #times - 3)
        best = math.min(best or median, median)
      end
      if #times >= cfg.paceLaps then break end
    end
  end
  return best or times[1]
end

local function status(self)
  if self.choice ~= 'auto' then
    return 'Manual mode for this session. Choose Auto to resume the earned level.'
  end
  if self.misses > 0 and self.earned ~= 'guided' then
    return 'One tough lap. A second brings back one level of help.'
  end
  if self.earned == 'solo' then
    if self.stats.soloN < 6 then return 'String together six clean Solo laps to see your pace trend.' end
    return 'Watch your spread as well as your pace. Can you repeat your quickest lap?'
  end
  local target = pace(self.rows)
  if not target then return 'Start with three clean laps at a repeatable pace.' end
  return string.format('%d/%d on pace. Aim for %s or quicker to earn %s.',
    self.good, cfg.advance, U.formatLap(target * (1 + cfg.margin)), Support.names[levels[index[self.earned]+1]])
end

local function plan(self, note)
  self.next = self.choice == 'auto' and self.earned or self.choice
  self.reason = note or status(self)
end

function Support.new()
  local s = setmetatable({ rows = {}, earned = 'guided', mode = 'guided',
    choice = 'auto', good = 0, misses = 0, stats = Support.statsFor({}) }, Support)
  plan(s)
  return s
end

-- Overrides are session-only. They never overwrite the automatic level.
function Support:select(choice)
  if choice ~= 'auto' and choice ~= 'guided' and choice ~= 'solo' then return end
  self.choice = choice
  plan(self)
end

function Support:startLap(lap, memory, repeating, playback)
  local mode = repeating and 'guided' or memory and 'memory' or self.next
  if playback then mode = Support.names[playback] and playback or 'guided' end
  self.mode, lap.help = mode, mode
  lap.adaptive = self.choice == 'auto' and not repeating and not playback and mode ~= 'memory'
  if repeating then lap.mixed = true end
  if self.mode == self.next then plan(self) end
end

-- Non-driving laps and traffic do not vote. Invalid solo attempts ARE
-- counted for reliability, but never enter the timing distribution.
local function classify(lap)
  if not lap.complete or lap.mixed or not Support.names[lap.help] or lap.invalid == 'pit'
      or lap.invalid == 'jump' or lap.invalid == 'drill' or lap.invalid == 'timing'
      or type(lap.timeMs) ~= 'number' or not (lap.timeMs >= config.lap.minLapMs and lap.timeMs < math.huge) then
    return 'skip'
  end
  if lap.traffic then return 'traffic' end
  return lap.valid and 'clean' or 'invalid'
end

function Support:finish(lap, segs)
  lap.quality = classify(lap)
  if not lap.complete or not Support.names[lap.help] then return end
  local target = pace(self.rows)
  local ms = lap.timeMs
  if type(ms) ~= 'number' or not (ms >= 0 and ms <= 86400000) then ms, lap.quality = 0, 'skip' end
  -- Keep partially assisted laps out of both clean comparison groups.
  local phase = lap.help
  if lap.requested or (lap.varied and lap.adaptive) then lap.help = 'adaptive' end
  local row = { help = lap.help, quality = lap.quality, timeMs = U.round(ms) }
  if row.quality == 'clean' and (row.help == 'solo' or row.help == 'guided') then
    row.splits = Split.capture(lap, segs)
  end
  self.rows[#self.rows + 1] = row
  if #self.rows > cfg.keep then table.remove(self.rows, 1) end
  self.stats = Support.statsFor(self.rows)
  self.split = Split.review(self.rows, segs)
  if self.mode == self.next then plan(self) end
  if not lap.adaptive or self.choice ~= 'auto' or phase ~= self.earned then return end
  if row.quality == 'traffic' or row.quality == 'skip' then return end
  local valid, level = row.quality == 'clean', index[self.earned]
  local quick = valid and (not target or row.timeMs <= target * (1 + cfg.margin))
  local slow = not valid or lap.needsHelp or (target and row.timeMs > target * (1 + cfg.recover))
  if level < #levels and lap.skillsReady == false then
    self.good = quick and math.min(cfg.advance-1,self.good+1) or 0
    self.misses = slow and level > 1 and self.misses + 1 or 0
    if self.misses >= cfg.restore then
      self.misses, self.earned = 0,levels[level-1]
    end
    plan(self,lap.reviewTurn and string.format('Hold the pace. T%d still needs two clean passes on target.', lap.reviewTurn)
      or 'Complete the corner checks before fading more cues.')
    return
  end
  self.good = quick and level < #levels and self.good + 1 or 0
  self.misses = slow and level > 1 and self.misses + 1 or 0
  local step = self.good >= cfg.advance and 1 or self.misses >= cfg.restore and -1 or 0
  if step == 0 then plan(self) return end
  self.good, self.misses, self.earned = 0, 0, levels[level + step]
  plan(self, step > 0 and 'Three clean laps on pace. Less help at the next timing line.'
    or 'Two laps off pace or invalid. One level of help returns at the line.')
end

-- Small, bounded per-combination store, separate from full telemetry. Match
-- raw car and circuit IDs too, since sanitised filenames can collide.
local function identity(track, car, grid)
  return string.format('PACECOACH-PROGRESS 1\n%s\n%s\n%d\n', track, car, grid)
end

function Support:encode(track, car, grid)
  local lines = { identity(track, car, grid) .. string.format('%s %d %d', self.earned, self.good, self.misses) }
  for _, r in ipairs(self.rows) do
    lines[#lines + 1] = string.format('%s %s %d', r.help, r.quality, r.timeMs)
      .. (r.splits and (' ' .. r.splits) or '')
  end
  return table.concat(lines, '\n') .. '\n'
end

function Support.load(text, track, car, grid)
  local head = identity(track, car, grid)
  if type(text) ~= 'string' or #text > cfg.keep * 4200 + 1024 then return Support.new() end
  text = text:gsub('\r\n', '\n')
  if text:sub(1, #head) ~= head or text:sub(-1) ~= '\n' then return Support.new() end
  local lines = text:sub(#head + 1):gmatch('([^\n]+)\n')
  local mode, good, misses = (lines() or ''):match('^(%a+) (%d+) (%d+)$')
  good, misses = tonumber(good), tonumber(misses)
  if not index[mode] or good >= cfg.advance or misses >= cfg.restore then return Support.new() end
  local s = Support.new()
  for line in lines do
    local help, q, time, token = line:match('^(%a+) (%a+) (%d+) ([%d%.,]+)$')
    if not help then
      help, q, time = line:match('^(%a+) (%a+) (%d+)$')
      token = ''
    end
    time = tonumber(time)
    if not Support.names[help] or not quality[q] or time > 86400000 or #token > 4096
        or (q ~= 'skip' and time < config.lap.minLapMs) or #s.rows >= cfg.keep then return Support.new() end
    s.rows[#s.rows + 1] = { help = help, quality = q, timeMs = time, splits = token ~= '' and token or nil }
  end
  if #s.rows == 0 then return Support.new() end
  s.mode, s.earned, s.good, s.misses = mode, mode, good, misses
  s.stats = Support.statsFor(s.rows)
  plan(s)
  return s
end

return Support
