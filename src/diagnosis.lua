-- Pit exercise. Commit both predictions before seeing a split. The second
-- answer is an observable difference, never a guess about what caused it.
local Sim, Metrics = require('src/sim'), require('src/metrics')
local cfg = require('src/config')
local Coach, Evidence = require('src/coach'), require('src/evidence')
local D = {}
D.__index = D
local fmt = string.format
local MAGIC, KEEP = 'PACECOACH-READS 1\n', 200
local modes = {guided = true, adaptive = true, light = true, route = true, solo = true}

local function finite(n)
  return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

-- Only outcomes are retained, so repeated guesses cannot change the score
-- and no telemetry, free text, car identifiers or names go into this file.
local function count(rows)
  local s = {attempts = #rows, correct = 0, turnHits = 0, signalHits = 0, unsure = 0,
    solo = 0, soloCorrect = 0, recent = math.min(10, #rows), recentCorrect = 0}
  for i, r in ipairs(rows) do
    local solo = r:sub(1, 1) == 'S'
    if solo then s.solo = s.solo + 1 end
    if r:find('?', 1, true) then s.unsure = s.unsure + 1 end
    if r:sub(2, 2) == 'Y' then s.turnHits = s.turnHits + 1 end
    if r:sub(3) == 'Y' then s.signalHits = s.signalHits + 1 end
    if r:sub(2) == 'YY' then
      s.correct = s.correct + 1
      if solo then s.soloCorrect = s.soloCorrect + 1 end
      if i > #rows - 10 then s.recentCorrect = s.recentCorrect + 1 end
    end
  end
  return s
end

function D.new(app)
  local self = setmetatable({rows = {}}, D)
  if app.dataDir and not app.playbackHelp then
    self.path = app.dataDir .. '/driver-reads.txt'
    local raw = Sim.loadFile(self.path)
    if raw then
      raw = raw:gsub('\r\n', '\n')
      local rest = raw:sub(#MAGIC + 1)
      if raw:sub(1, #MAGIC) ~= MAGIC or #rest > KEEP * 4 or #rest % 4 ~= 0 then self.readOnly = true end
      if not self.readOnly then
        for i = 1, #rest, 4 do
          local r = rest:sub(i, i + 3)
          if not r:match('^[SC][YN?][YN?]\n$') then self.readOnly = true self.rows = {} break end
          self.rows[#self.rows + 1] = r:sub(1, 3)
        end
      end
    end
  end
  self.stats = count(self.rows)
  return self
end

function D:summary()
  local s = self.stats
  if s.attempts == 0 then return 'No lap predictions yet.' end
  local solo = s.solo > 0 and fmt('Solo %d/%d.', s.soloCorrect, s.solo) or 'No Solo reads yet.'
  return fmt('Both right %d/%d. Turns %d/%d. Signals %d/%d. %s',
    s.correct, s.attempts, s.turnHits, s.attempts, s.signalHits, s.attempts, solo)
end

function D:skip() self.pending, self.result = nil, nil end
function D:reset() self:skip() self.last = nil end

local function reference(app)
  local r = app.coachPlan and app.coachPlan.lap
  local label = app.coachLabel
  -- A modelled limit lap is useful for targets, but cannot tell us what
  -- a driver actually did. Fall back to the previous personal best.
  if not r or label == 'estimate' or label == 'limit' or r.estimated or r.source == 'limit' then
    r, label = app.best, 'own'
  end
  if not r or not r.valid or r.invalid or not r.complete or r.estimated or r.source == 'limit'
      or r.source == 'estimate' or r.traffic or r.mixed or r.quality == 'traffic'
      or r.quality == 'invalid' or (r.quality == 'skip' and r.help ~= 'unknown')
      or not finite(r.timeMs) or r.timeMs <= 0 then return end
  return r, require('src/strings').who[label] or 'the reference lap'
end

-- Exclude patched cells and segments which require the previous lap.
local function elapsed(lap, seg)
  if not lap.t or not seg or seg.from >= seg.to then return end
  local last = lap.t[seg.from - 1]
  for j = seg.from, seg.to do
    local t = lap.t[j]
    if not finite(t) or t < 0 or t > lap.timeMs or (j > 1 and (not finite(last) or t <= last)) then return end
    last = t
  end
  return last - lap.t[seg.from]
end

local function candidates(app, lap, ref)
  local rows = {}
  for k, seg in ipairs(app.segs or {}) do
    local r = lap.turns and lap.turns[k]
    local ms, baseline = elapsed(lap, seg), elapsed(ref, seg)
    if ms and baseline and app.track.corners[k] and r and r.valid and not r.traffic and not r.mixed
        and not r.drill and r.id ~= 'offTrack' and (lap.help ~= 'solo' or r.help == 'solo') then
      rows[#rows + 1] = {k = k, loss = ms - baseline}
    end
  end
  table.sort(rows, function(a, b) return a.loss > b.loss end)
  if #rows < 2 or rows[1].loss < cfg.coach.vagueMs or rows[1].loss - rows[2].loss < cfg.coach.minLossMs then return end
  local k = rows[1].k
  while #rows > 3 do rows[#rows] = nil end
  table.sort(rows, function(a, b) return a.k < b.k end)
  return rows, k
end

local function signals(q, got, ref, reliable, mph)
  local options, distractors = {}, {}
  local function add(id, group, label, amount, floor, proof, try)
    if not finite(amount) then return end
    local row = {id = id, group = group, label = label, proof = proof, try = try}
    if amount >= floor then options[#options + 1] = row
    elseif amount <= floor * .4 then distractors[#distractors + 1] = row end
  end
  local d = Coach.detail(ref, got)
  local scale, unit = mph and .621371 or 1, mph and 'mph' or 'km/h'
  local function speed(v) return fmt('%.1f %s', math.abs(v) * scale, unit) end
  if reliable and not (d.brakeClipped or d.refBrakeClipped) and finite(d.brakeDiffM) then
    local m = d.brakeDiffM
    add('early', 'brake', 'Braked 10+ m earlier', m, 10, fmt('You started braking %.1f m earlier.', m),
      'Keep the approach speed steady and use the same brake board twice.')
    add('late', 'brake', 'Braked 10+ m later', -m, 10, fmt('You started braking %.1f m later.', -m),
      'Repeat a comfortable brake point and compare your minimum speed.')
  end
  if reliable and finite(d.throttleDiffM) then
    local m = d.throttleDiffM
    add('power', 'gas', 'Picked up power 10+ m later', m, 10, fmt('You picked up power %.1f m later.', m),
      'Hold the entry steady. Look for one squeeze of power you can keep.')
  end
  -- Direct observations on the player's lap still work if the AI car has
  -- derived pedals. No claim about its actual pedal use is then possible.
  if got.throttleJ then
    add('lift', 'gas', 'Lifted again after adding power', got.lifts, 1,
      'You lifted after getting back on the power.',
      'Try a gentler first squeeze. Check whether you can stay on the power.')
  end
  add('coast', 'coast', 'Coasted for 15+ m', got.coastM, 15,
    fmt('You covered %.1f m with both pedals off.', got.coastM),
    'Keep the entry steady. Notice the gap between releasing the brake and picking up power.')
  local floor = mph and 3 or 5
  add('minimum', 'minimum', fmt('Minimum speed %d+ %s lower', floor, unit), -d.minDiffKmh * scale, floor,
    'Your minimum speed was ' .. speed(d.minDiffKmh) .. ' lower.',
    'Repeat the entry. Watch where the car reaches its lowest speed.')
  add('exit', 'exit', fmt('Exit speed %d+ %s lower', floor, unit), d.exitDiffKmh * scale, floor,
    'You left the corner ' .. speed(d.exitDiffKmh) .. ' slower.',
    'Hold the entry steady. Compare your two exit speeds at the same marker.')
  if not got.brakeClipped and finite(got.brakeEndRelM) then
    add('release', 'brake', 'Still braking 10 m past turn-in', got.brakeEndRelM, 10,
      fmt('You released the brake %.1f m after turn-in.', got.brakeEndRelM),
      'Keep the brake marker fixed. Notice how you release the pedal as you turn.')
  end
  -- Never treat an unmeasured or ambiguous alternative as incorrect.
  local answer = options[1]
  if not answer then return end
  local used = {[answer.group] = true}
  q.options = {}
  local seed = q.number + math.floor(got.timeMs / 10)
  for i = 1, #distractors do
    local r = distractors[1 + (seed + i) % #distractors]
    if not used[r.group] then
      used[r.group] = true
      q.options[#q.options + 1] = r
      if #q.options == 2 then break end
    end
  end
  if #q.options < 1 then return end
  table.insert(q.options, 1 + seed % (#q.options + 1), answer)
  q.answer, q.proof, q.experiment = answer.id, answer.proof, answer.try
  q.chain = Evidence.chain({detail = d, exitMs = d.exitMs, lossMs = q.loss}, mph)
  return true
end

function D:finish(app, lap)
  if self.last == lap then return end
  self:skip()
  self.last = lap
  if not lap or not lap.valid or lap.invalid or not lap.complete or lap.quality ~= 'clean' or lap.traffic or lap.mixed
      or not modes[lap.help] or (lap.varied and lap.help == 'solo') or lap.requested or lap.plateau or lap.profileTest or lap.recall
      or app.playbackHelp or not app.track or app.recall or (app.profile and app.profile.active)
      or (app.school and app.school.active) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active)
      or (app.settings and app.settings.repeatCorner) or not finite(lap.timeMs) or lap.timeMs <= 0 then return end
  local ref, label = reference(app)
  if not ref or ref.n ~= lap.n or lap.n ~= app.track.n then return end
  local rows, k = candidates(app, lap, ref)
  if not rows then return end
  local c, seg = app.track.corners[k], app.segs[k]
  -- Measure the original samples only through the exit for pedal cues.
  -- The complete time loss includes the straight that follows it.
  local n = lap.n
  local cells = math.min(seg.cells, (c.endCell - seg.from) % n + math.floor(cfg.metrics.exitPadM / app.track.cellM))
  local zone = {from = seg.from, cells = cells, to = seg.from + cells}
  local function measure(src)
    if not (src.t and src.v and src.brake and src.gas and src.steer and src.gear and src.x and src.z) then return end
    for i = zone.from, zone.to do
      local v, b, g = src.v[i], src.brake[i], src.gas[i]
      if not finite(v) or v < 0 or v > 1500 or not finite(b) or b < 0 or b > 1
          or not finite(g) or g < 0 or g > 1 then return end
    end
    local sl = Metrics.slice(app.track, src, nil, zone)
    if sl then return Metrics.measure(sl, app.track, c, zone, cfg.metrics) end
  end
  local got, base = measure(lap), measure(ref)
  if not got or not base then return end
  local q = {k = k, rows = rows, number = (app.lapNumber or 0) + 1, mode = lap.help, reference = label,
    loss = elapsed(lap, seg) - elapsed(ref, seg)}
  local real = ref.pedals ~= 'derived' and (ref.source ~= 'ai' or ref.pedals == 'measured')
  if signals(q, got, base, real, app.settings and app.settings.mph) then self.pending = q end
end

function D:pickTurn(k)
  local q = self.pending
  if not q or q.turn then return end
  if k == '?' then q.turn = k return true end
  for _, row in ipairs(q.rows) do if row.k == k then q.turn = k return true end end
end

local function grade(choice, key)
  return choice == '?' and '?' or choice == key and 'Y' or 'N'
end

function D:pickSignal(id)
  local q = self.pending
  if not q or not q.turn then return end
  local chosen
  for _, opt in ipairs(q.options) do if opt.id == id then chosen = opt.label end end
  if not chosen and id ~= '?' then return end
  q.choice = chosen or 'Not sure'
  q.turnHit, q.signalHit = q.turn == q.k, id == q.answer
  self.result, self.pending = q, nil
  local row = (q.mode == 'solo' and 'S' or 'C') .. grade(q.turn, q.k) .. grade(id, q.answer)
  self.rows[#self.rows + 1] = row
  if #self.rows > KEEP then table.remove(self.rows, 1) end
  self.stats = count(self.rows)
  if self.path and not self.readOnly then
    self.saved = Sim.saveFile(self.path, MAGIC .. table.concat(self.rows, '\n') .. '\n')
  end
  return true
end

return D
