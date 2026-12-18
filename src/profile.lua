-- Local driver notebook. Keep the measurements, not a permanent ability
-- score. Historical target laps may differ even at the same corner.
local Sim = require('src/sim')
local U = require('src/util')
local cfg = require('src/config')
local Profile = {}
Profile.__index = Profile

local DAY, MAX_ROWS, MAX_BYTES = 86400, 360, 1024 * 1024
local MAGIC = 'PACECOACH-DRIVER 1'
local modes = require('src/support').names
local skills = {
  { name = 'Brake point', field = 'brakeDiffM', tolerance = cfg.lesson.brakeWithinM },
  { name = 'Brake release', field = 'releaseDiffM', tolerance = cfg.coach.trailShortM },
  { name = 'Mid-turn line', field = 'wideM', tolerance = cfg.coach.lineM },
  { name = 'Throttle', field = 'throttleDiffM', tolerance = cfg.lesson.throttleWithinM },
  { name = 'Steering', field = 'reversalDiff', tolerance = cfg.coach.busyHandsExtra - 1, oneWay = true },
  { name = 'Exit speed', field = 'exitDiffKmh', tolerance = cfg.lesson.exitWithinKmh, oneWay = true },
}
Profile.skills = skills

-- Matching tolerances are filters for large changes, never corrections to
-- the recorded time. Missing values reduce confidence instead of becoming 0.
local numeric = { 'fuel', 'tyreTemp', 'wear', 'roadTemp', 'wet', 'grip' }
local limits = { 5, 10, .05, 5, .05, .02 }
local readable = { tyreTemp = 'tyre temperature', roadTemp = 'road temperature', wet = 'surface wetness' }
local categorical = { 'compound', 'assists', 'setup' }

local function finite(v)
  return type(v) == 'number' and v == v and math.abs(v) < 1e12
end

local function number(v)
  return finite(v) and tostring(v) or '-'
end

-- Preserve exact IDs (including spaces and punctuation) in a line format.
local function quote(v)
  if type(v) ~= 'string' or v == '' then return '-' end
  return '=' .. v:gsub('[^%w_.%-]', function(b) return string.format('%%%02X', b:byte()) end)
end

local function unquote(v)
  if v == '-' then return nil end
  assert(v:sub(1,1) == '=')
  return (v:sub(2):gsub('%%(%x%x)', function(b) return string.char(tonumber(b,16)) end))
end

local function pack(row)
  local fields = { row.session, row.at, quote(row.track), quote(row.car), row.grid, row.help, row.ms }
  for _, name in ipairs(numeric) do fields[#fields+1] = number(row.conditions[name]) end
  for _, name in ipairs(categorical) do fields[#fields+1] = quote(row.conditions[name]) end
  for k, turn in pairs(row.turns) do
    local a = { k, turn.apex, number(turn.brake), number(turn.approach) }
    for i = 1, #skills do a[#a+1] = number(turn[i]) end
    fields[#fields+1] = table.concat(a, ',')
  end
  return table.concat(fields, ' ')
end

local function parse(line)
  local read = line:gmatch('%S+')
  local function num(value, optional)
    if optional and value == '-' then return nil end
    local n = tonumber(value)
    assert(finite(n))
    return n
  end
  local row = { session = num(read()), at = num(read()), track = unquote(read()), car = unquote(read()),
    grid = num(read()), help = read(), ms = num(read()), conditions = {}, turns = {}, text = line }
  assert(row.track and row.car and modes[row.help] and row.session >= 1 and row.ms > 0 and row.ms <= 86400000)
  for _, name in ipairs(numeric) do row.conditions[name] = num(read(), true) end
  for _, name in ipairs(categorical) do row.conditions[name] = unquote(read()) end
  for item in read do
    local v = item:gmatch('[^,]+')
    local k = num(v())
    assert(k >= 1 and k <= cfg.grid.maxCells and k % 1 == 0 and not row.turns[k])
    local turn = { apex = num(v()), brake = num(v(), true), approach = num(v(), true) }
    for i = 1, #skills do turn[i] = num(v(), true) end
    assert(not v())
    row.turns[k] = turn
  end
  return row
end

local function load(text)
  assert(#text <= MAX_BYTES and text:sub(-1) == '\n')
  local lines = text:gmatch('([^\n]+)\n')
  assert(lines() == MAGIC)
  local last = unquote(lines())
  local rows = {}
  for line in lines do
    local row = parse(line)
    assert(#rows < MAX_ROWS and (not rows[#rows] or rows[#rows].session <= row.session))
    rows[#rows+1] = row
  end
  return rows, last
end

local function save(self)
  if not self.path or self.readOnly then return end
  local lines = { MAGIC, quote(self.last) }
  for _, r in ipairs(self.rows) do lines[#lines+1] = r.text end
  self.saved = Sim.saveFile(self.path, table.concat(lines, '\n') .. '\n')
end

local function snapshot(self, app, lap)
  local r = { session = self.session, at = Sim.now() or 0, track = app.trackId, car = app.carId,
    grid = app.n or 0, help = lap.help, ms = U.round(lap.timeMs), conditions = {}, turns = {} }
  local c = lap.conditions or {}
  for _, name in ipairs(numeric) do if finite(c[name]) then r.conditions[name] = c[name] end end
  for _, name in ipairs(categorical) do
    if type(c[name]) == 'string' and #c[name] <= 160 and c[name] ~= '' then r.conditions[name] = c[name] end
  end
  for k, pass in pairs(lap.turns or {}) do
    local d = pass.detail
    if d and d.measured ~= false and pass.valid ~= false and not pass.drill and not pass.mixed and not pass.traffic and not d.offTrack and pass.id ~= 'offTrack'
        and (lap.help ~= 'solo' or pass.help == nil or pass.help == 'solo') then
      local corner = app.track and app.track.corners[k]
      local turn = { apex = corner and corner.apexCell or 0 }
      if not d.brakeClipped and finite(d.brakeRelM) then turn.brake = U.round(d.brakeRelM * 10) / 10 end
      if finite(d.approachKmh) then turn.approach = U.round(d.approachKmh*10)/10 end
      for i, skill in ipairs(skills) do
        local v = d[skill.field]
        if finite(v) and not (i == 1 and (d.brakeClipped or d.refBrakeClipped)) then turn[i] = U.round(v * 10) / 10 end
      end
      r.turns[k] = turn
    end
  end
  r.text = pack(r)
  return r
end

-- Each observed turn gets a vote only on channels it actually supplied.
-- Repetition requires at least two misses within each counted combination.
local function analyse(self)
  local counts, combos, sessions = {}, {}, {}
  for i = 1, #skills do counts[i] = { n = 0, hit = 0, solo = 0, soloHit = 0, misses = {}, repeats = 0, turns = {} } end
  local nc, ns = 0, 0
  for _, row in ipairs(self.rows) do
    local key = row.track .. '\0' .. row.car
    if not combos[key] then nc, combos[key] = nc + 1, true end
    if not sessions[row.session] then ns, sessions[row.session] = ns + 1, true end
    for k, turn in pairs(row.turns) do
      for i, skill in ipairs(skills) do
        local value, c = turn[i], counts[i]
        if value then
          local hit = (skill.oneWay and value or math.abs(value)) <= skill.tolerance and 1 or 0
          c.n, c.hit = c.n + 1, c.hit + hit
          if row.help == 'solo' then c.solo, c.soloHit = c.solo + 1, c.soloHit + hit end
          if hit == 0 then
            c.misses[key] = (c.misses[key] or 0) + 1
            if c.misses[key] == 2 then c.repeats = c.repeats + 1 end
          end
          if row.track == self.track and row.car == self.car and row.grid == self.grid then
            local t = c.turns[k]
            if not t or t.apex ~= turn.apex then t = { apex = turn.apex, hit = 0, n = 0 } c.turns[k] = t end
            t.n, t.hit, t.last = t.n + 1, t.hit + hit, value
          end
        end
      end
    end
  end
  local strongest
  for i, c in ipairs(counts) do
    if c.repeats > 0 and (not strongest or c.repeats > counts[strongest].repeats
        or (c.repeats == counts[strongest].repeats and c.n - c.hit > counts[strongest].n - counts[strongest].hit)) then
      strongest = i
    end
  end
  self.counts, self.combos, self.sessions, self.strongest = counts, nc, ns, strongest
end

-- A transfer test compares repeatability, never lap times between cars or
-- tracks. Measure the range of three actual brake starts relative to turn-in.
local function repeatability(rows)
  if #rows ~= 3 then return end
  local hit, n, partial = 0, 0, false
  for k, a in pairs(rows[1].turns) do
    local b, c = rows[2].turns[k], rows[3].turns[k]
    if b and c and a.brake and b.brake and c.brake and a.apex == b.apex and a.apex == c.apex then
      local speeds = a.approach and b.approach and c.approach
      if not speeds or math.max(a.approach,b.approach,c.approach) - math.min(a.approach,b.approach,c.approach) <= 5 then
        local range = math.max(a.brake,b.brake,c.brake) - math.min(a.brake,b.brake,c.brake)
        if range <= cfg.lesson.steadyBrakeM then hit = hit + 1 end
        n = n + 1
        if not speeds then partial = true end
      end
    end
  end
  if n > 0 then return { hit = hit, n = n, partial = partial } end
end

-- Freeze complete, consecutive three-Solo windows before the session starts.
-- A later attempt never replaces a missing sample in the selected window.
function Profile:restart(app)
  self.session = (self.session or 0) + 1
  self.active, self.started, self.closed, self.note = nil, nil, nil, nil
  self.baseline, self.source, self.days = nil, nil, nil
  local groups, now = {}, Sim.now()
  for i = #self.rows, 1, -1 do
    local r = self.rows[i]
    local here = r.track == self.track and r.car == self.car
    if here and self.days == nil then
      self.days = now and r.at > 0 and now >= r.at and math.floor((now - r.at) / DAY) or false
    end
    if r.help == 'solo' then
      local g = groups[r.session] or {}
      groups[r.session] = g
      if #g < 3 then
        g[#g+1] = r
        if #g == 3 then
          if here and r.grid == self.grid and not self.baseline then self.baseline = g end
          if not here and not self.source then
            local check = repeatability(g)
            if check then check.track, check.car = r.track, r.car self.source = check end
          end
        end
      end
    end
  end
end

function Profile.new(app)
  local self = setmetatable({ rows = {}, track = app.trackId, car = app.carId, grid = app.n or 0 }, Profile)
  if app.dataDir and app.trackId and app.carId and app.trackId ~= 'unknown_track' and app.carId ~= 'unknown_car' then
    self.path = app.dataDir .. '/driver-profile.txt'
    local text = Sim.loadFile(self.path)
    if text then
      local ok, rows, last = pcall(load, text:gsub('\r\n', '\n'))
      if ok then self.rows, self.last = rows, last else self.readOnly = true end
    end
  end
  self.session = self.rows[#self.rows] and self.rows[#self.rows].session or 0
  self:restart(app)
  analyse(self)
  return self
end

function Profile:pattern()
  local i = self.strongest
  if not i then return 'No repeated misses yet. More clean laps will fill in the picture.' end
  local c = self.counts[i]
  return string.format('%s outside the window on %d of %d passes. Repeated in %d car/track %s.',
    skills[i].name, c.n - c.hit, c.n, c.repeats, c.repeats == 1 and 'pair' or 'pairs')
end

function Profile:summary()
  if self.active then return self.active.title .. '   ' .. #self.active.rows .. ' of 3 clean Solo laps.' end
  return self:pattern()
end

local function compare(rows, prior)
  local missing = false
  for i, r in ipairs(rows) do
    local a, b = r.conditions, prior[4-i].conditions
    for j, field in ipairs(numeric) do
      if a[field] == nil or b[field] == nil then missing = true
      elseif math.abs(a[field]-b[field]) > limits[j] then return false, field end
    end
    for _, field in ipairs(categorical) do
      if not a[field] or not b[field] then missing = true
      elseif a[field] ~= b[field] then return false, field end
    end
  end
  return true, missing and 'Some conditions unknown.' or 'Recorded conditions comparable.'
end

Profile.matchConditions = compare

local function median(rows)
  local a,b,c = rows[1].ms, rows[2].ms, rows[3].ms
  return a+b+c - math.min(a,b,c) - math.max(a,b,c)
end

local function result(self, test)
  local when = Sim.dateText(test.rows[3].at > 0 and test.rows[3].at or nil)
  local title = test.title .. (when and ('   ' .. when) or '') .. '   /   ' .. self.track .. '   /   ' .. self.car .. '   '
  if test.kind == 'transfer' then
    local here, src = repeatability(test.rows), self.source
    if not here then return title .. 'No turn had three comparable brake points. No comparison.' end
    return title .. string.format('Brake points within %d m across all three Solo laps at %d/%d turns here, %d/%d at %s in %s. Different corners and conditions limit this comparison.',
      cfg.lesson.steadyBrakeM, here.hit, here.n, src.hit, src.n, src.track, src.car)
      .. ((here.partial or src.partial) and ' Some approach speeds unknown.' or '')
  end
  local now = median(test.rows)
  local pace = 'Cold Solo median ' .. U.formatLap(now) .. '. '
  if not self.baseline then return title .. pace .. 'This run sets a baseline for your next visit.' end
  local match, note = compare(test.rows, self.baseline)
  if not match then return title .. pace .. 'No comparison. Conditions changed (' .. (readable[note] or note) .. ').' end
  local prior = median(self.baseline)
  local trend = math.abs(now - prior) <= prior * .001 and 'Steady'
    or string.format('%.3f s %s', math.abs(now-prior)/1000, now < prior and 'faster' or 'slower')
  return title .. pace .. trend .. ' vs ' .. U.formatLap(prior) .. ' on three earlier Solo laps. ' .. note
end

local function restore(app, test)
  if not test.restored and app.support.choice == 'solo' then app.support:select(test.savedChoice) end
  test.restored = true
end

function Profile:cancel(app, reason)
  if not self.active then return end
  restore(app, self.active)
  self.active, self.note = nil, reason or 'Check cancelled. Your previous choice resumes at the line.'
end

function Profile:arm(app, kind)
  if self.active or app.playbackHelp or not self.path or (app.car.speedKmh or 0) > 5
      or app.pendingLap or app.recall or (app.settings and app.settings.repeatCorner)
      or (app.challenges and app.challenges.shot) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active) or (app.school and app.school.active) then return false end
  local lap = app.recorder and app.recorder.lap
  if kind == 'cold' then
    if self.closed or (lap and (lap.filled or 0) > 0) then return false end
  elseif kind ~= 'transfer' or not self.source then return false end
  local title = kind == 'transfer' and 'Transfer check'
    or (self.baseline and self.days and self.days >= 7 and '7-day return' or 'Cold check')
  self.active = { title = title, kind = kind, savedChoice = app.support.choice, rows = {} }
  self.note = nil
  app.support:select('solo')
  -- At rest before the very first sample, suppress cues on the out-lap
  -- too. Never reinterpret a partially driven lap as unassisted.
  if lap and lap.help and not self.closed and (lap.filled or 0) == 0 then
    app.support:startLap(lap, false, false)
    if app.fade then app.fade:plan(lap) end
    if not (lap.mixed or app.car.inPit or app.car.inPitlane) then self:startLap(app, lap) end
  end
  return true
end

function Profile:startLap(app, lap)
  if self.started and self.started ~= lap then self.closed = true end
  self.started = lap
  local t = self.active
  if not t then return end
  -- A stationary start in the pit box comes with an out-lap. It receives
  -- no hints and consumes none of the three timed attempts.
  if not t.current and (app.car.inPit or app.car.inPitlane) then return end
  if t.current and not t.current.complete and not t.current.profileDone and t.current ~= lap
      and (t.current.filled or 0) > 0 then
    self:cancel(app, 'A partial lap interrupted the check.')
    return
  end
  -- The official verdict for the previous lap arrives after this crossing.
  local pending = t.current and t.current.complete and not t.current.profileDone
  local index = #t.rows + (pending and 2 or 1)
  if index > 3 then return end
  if lap.help ~= 'solo' or app.support.choice ~= 'solo' then
    self:cancel(app, 'A different mode took over. Check cancelled.')
    return
  end
  t.current, lap.profileTest = lap, t
  if index == 3 then restore(app, t) end
end

function Profile:finish(app, lap)
  if app.playbackHelp or not self.path or lap.profileDone then return end
  lap.profileDone, self.closed = true, true
  local r, mixed = nil, lap.mixed or lap.varied
  if lap.help == 'solo' then
    for _, pass in pairs(lap.turns or {}) do
      if pass.help and pass.help ~= 'solo' then mixed = true break end
    end
  end
  if lap.quality == 'clean' and modes[lap.help] and finite(lap.timeMs) and lap.timeMs > 0
      and not lap.mixed and not lap.traffic and lap.valid ~= false and lap.complete ~= false
      and not (lap.help == 'solo' and mixed) then
    r = snapshot(self, app, lap)
    self.rows[#self.rows+1] = r
    local size = 2048
    for i = #self.rows, 1, -1 do size = size + #self.rows[i].text + 1 end
    while #self.rows > MAX_ROWS or size > MAX_BYTES do
      size = size - #table.remove(self.rows, 1).text - 1
    end
    analyse(self)
  end
  local test = self.active
  if test and lap.profileTest == test then
    if not r or lap.help ~= 'solo' then
      self:cancel(app, 'The check needs three clean Solo laps. This lap was excluded.')
    else
      test.rows[#test.rows+1] = r
      if #test.rows == 3 then
        self.last = result(self, test)
        self.active = nil
      end
    end
  end
  if r then save(self) end
end

return Profile
