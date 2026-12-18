-- Pit school. A correct answer, a logged experiment and an observed
-- driving result are deliberately different records. No XP or skill score.
local U, Sim = require('src/util'), require('src/sim')
local School = {}
School.__index = School

-- Each test states the observable we can actually check in the sim.
School.chapters = {
  {
    title = 'Feel the car', skill = 'Grip and balance',
    ask = 'You add steering under heavy braking. Which tyres have less grip left for turning?',
    options = { 'Front', 'Neither' }, answer = 1,
    why = 'The front tyres share their grip between slowing and turning. Notice how the car responds as you ease the brake.',
    drill = 'Hold a comfortable line. Repeat your speed at the same apex marker within 3 km/h on two clean laps.',
    need = 2, turn = true,
  },
  {
    title = 'Stop', skill = 'Threshold braking',
    ask = 'Your braking point keeps moving. What would make a better reference?',
    options = { 'The ghost', 'A trackside board' }, answer = 2,
    why = 'A board stays put. Threshold braking means slowing as hard as the grip allows before the tyres lock. Start with a repeatable marker and watch the pressure trace. Pedal position alone cannot tell you the grip limit.',
    drill = 'Choose a straight braking zone. Use a fixed landmark. Repeat your brake point within 5 m at approach speeds within 5 km/h.',
    need = 2, turn = true,
  },
  {
    title = 'Turn', skill = 'The apex experiment',
    ask = 'Which apex often leaves more room to unwind the wheel onto a long straight?',
    options = { 'Early', 'Late' }, answer = 2,
    why = 'A later apex can open up the exit. It may also cost time on entry. Test the trade in solo practice at an easy pace.',
    drill = 'Plan three lines in order. Early apex, middle, late. Keep the same entry speed. We log the split and exit speed. You judge the line.',
    need = 3, turn = true,
  },
  {
    title = 'Accelerate', skill = 'Throttle pickup',
    ask = 'You need a second lift on exit. Which change is worth testing first?',
    options = { 'Build power later', 'Add more lock' }, answer = 1,
    why = 'As you unwind the wheel, the tyres can take more drive. Try one squeeze you can sustain.',
    drill = 'Pick a slow bend. On two clean laps, build from below 20% to at least 60% throttle with no lift of 25 points before exit.',
    need = 2, turn = true,
  },
  {
    title = 'Combine', skill = 'Brake release',
    ask = 'As steering lock builds, how can you free some front grip?',
    options = { 'Add pressure', 'Taper the brake' }, answer = 2,
    why = 'Use a smooth release to blend braking and turning. Listen for the front tyres. This exercise measures pedal shape only.',
    drill = 'Use a long braking zone. Twice, taper from at least 50% brake to below 10% over three or more falling samples without a second squeeze.',
    need = 2, turn = true,
  },
  {
    title = 'Read the circuit', skill = 'Linked turns',
    ask = 'Taking every inch of T1 leaves you badly placed for T2. What should you time?',
    options = { 'Both turns', 'T1 alone' }, answer = 1,
    why = 'A calmer first exit can give you a better run through the second turn. Look beyond the first apex.',
    drill = 'Record a baseline through two turns. Leave room at the first exit. Find 0.08 s across the pair while keeping the second exit speed.',
    need = 2, turn = true,
  },
  {
    title = 'Race', skill = 'Sharing a corner',
    ask = 'A rival is still alongside at turn-in. What line do you plan?',
    options = { 'Normal hot lap', 'Leave space' }, answer = 2,
    why = 'The usual apex may already belong to another car. Pick a line that leaves room for both cars and a margin for error.',
    drill = 'On your own, imagine a car on the inside. Try a wider arc. With offline AI, you can review a real encounter in the pits.',
  },
  {
    title = 'Mastery', skill = 'The quiet lap',
    ask = 'Which run tells you more about what stuck?',
    options = { 'Tomorrow, Solo', 'Now, with cues' }, answer = 1,
    why = 'Try the skill again after a break before taking hints. Keep tyres, setup and fuel similar. One run cannot establish lasting mastery.',
    drill = 'Set three clean Guided laps first. Run a clean Solo lap within 1.2% of their median or faster. No corner may lose 0.50 s or more against the reference.',
    need = 1, solo = true,
  },
  {
    title = 'Three of a kind', skill = 'Exit rhythm',
    drill = 'Three clean exits at one corner. Keep the fastest and slowest within 2 km/h.',
    need = 3, turn = true,
  },
  {
    title = 'Beat your best', skill = 'Solo time trial',
    drill = 'Beat the personal best you had when you started this challenge on a clean Solo lap.',
    need = 1, solo = true,
  },
  {
    title = 'The comeback', skill = 'Revisit a turn',
    drill = 'Match the turn from your saved best twice. Stay within 0.08 s and 2 km/h of its exit speed or better.',
    need = 2, turn = true,
  },
  {
    title = 'Clean sheet', skill = 'Track limits',
    drill = 'Finish three clean laps in a row. A cut resets your run. Laps in traffic sit out.',
    need = 3,
  },
  {
    title = 'Graduation drive', skill = 'Three Solo laps',
    drill = 'Hold three clean Solo laps within 1.2% of your Guided median or faster. Avoid losing 0.50 s or more twice at the same measured turn.',
    need = 3, solo = true,
  },
}

School.lessons = 8
local fmt = string.format

-- Store only the checkpoint names. Never resume stale targets or force a
-- driver back into Solo when the simulator opens again.
function School.new(app)
  local s = setmetatable({ page = 1, known = {}, passed = {}, guesses = {} }, School)
  local track, car = app.trackId, app.carId
  if app.dataDir and track and car and track ~= 'unknown_track' and car ~= 'unknown_car' then
    s.path = app.dataDir .. '/' .. U.safeName(track) .. '__' .. U.safeName(car) .. '.school.txt'
    s.header = fmt('PACECOACH-SCHOOL 1\n%s\n%s\n%d\n', track, car, app.n or 0)
    local text = Sim.loadFile(s.path)
    if text and #text < 4096 then
      text = text:gsub('\r\n', '\n')
      if text:sub(1, #s.header) == s.header then
        for line in text:sub(#s.header + 1):gmatch('[^\n]+') do
          local id, known, result = line:match('^(%d+) ([01]) (%a+)$')
          id = tonumber(id)
          local c = School.chapters[id]
          if c then
            if known == '1' and c.ask then s.known[id] = true end
            if c.need and (not c.ask or s.known[id]) and (result == 'solo' or
                result == 'logged' or (result == 'practice' and not c.solo)) then
              s.passed[id] = result
            end
          end
        end
      end
    end
  end
  return s
end

function School:save()
  if not self.path then self.saved = false return end
  local lines = { self.header }
  for i = 1, #School.chapters do
    if self.known[i] or self.passed[i] then
      lines[#lines + 1] = fmt('%d %d %s\n', i, self.known[i] and 1 or 0, self.passed[i] or 'none')
    end
  end
  self.saved = Sim.saveFile(self.path, table.concat(lines))
end

function School:answer(choice)
  local i = self.page
  local c = School.chapters[i]
  if not c.options or not c.options[choice] or self.active then return end
  self.guesses[i] = choice
  if choice == c.answer and not self.known[i] then self.known[i] = true self:save() end
end

local function finite(n)
  return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

-- Compare the exact same entry and exit cells, without borrowing timing
-- from the previous lap or accepting a patched speed sample.
local function sector(lap, a, b)
  if not lap or not lap.t or not lap.v or not a or not b or a >= b then return end
  local last = lap.t[a == 1 and (lap.n or #lap.t) or a-1]
  if not finite(last) or last < 0 then return end
  for i = a, b do
    local stamp = lap.t[i]
    if not finite(stamp) or stamp < 0 or (i == 1 and stamp >= last) or (i > 1 and stamp <= last) then return end
    last = stamp
  end
  if not finite(lap.v[b]) or lap.v[b] <= 0 or not finite(lap.v[a]) or lap.v[a] <= 0 then return end
  return { ms = U.round(last - lap.t[a]), v = lap.v[b], entry = lap.v[a] }
end

local function restore(app, a)
  if a.restore and app.support and app.support.choice == 'solo' then app.support:select(a.restore) end
end

function School:cancel(app)
  if self.active then restore(app, self.active) end
  self.active, self.feedback = nil, 'Exercise stopped. No new result recorded.'
end

function School:start(app, solo)
  local i = self.page
  local c = School.chapters[i]
  if self.active or not c.need or (c.ask and not self.known[i]) or app.playbackHelp
      or (app.car and app.car.speedKmh or 0) > 5 then return end
  local function blocked(msg) self.feedback = msg return false end
  if app.recall or (app.challenges and app.challenges.shot) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active) or (app.profile and app.profile.active) or (app.settings and app.settings.repeatCorner) then
    return blocked('Finish the other exercise or stop corner repeat first.')
  end
  local k = self.turn or 1
  local corners = app.track and app.track.corners or {}
  local turn = corners[k]
  local a = { id = i, k = k, count = 0, samples = {}, solo = c.solo or solo == true, track = app.track,
    starting = app.recorder and app.recorder.lap, pending = app.pendingLap and app.pendingLap.lap }
  if not app.track then return blocked('Wait until the circuit map is ready.') end
  if c.turn then
    if not turn then return blocked('Pick a turn on a mapped circuit.') end
    local last = i == 6 and corners[k+1] or turn
    if (i == 6 and not corners[k+1]) or turn.startCell >= turn.endCell or turn.startCell >= last.endCell then
      return blocked('Pick a section that finishes before the timing line.')
    end
    a.from, a.to, a.apex = turn.startCell, last.endCell, turn.apexCell
    if i == 2 or i == 5 then
      local seg = app.segs and app.segs[k]
      a.from = seg and seg.from <= turn.startCell and seg.from or 1
    end
  end
  if i == 10 or i == 11 then
    local b = app.best
    if not b or not b.valid or not finite(b.timeMs) or b.timeMs <= 0 or b.traffic or b.mixed or b.quality == 'traffic'
        or (b.help ~= 'unknown' and b.quality == 'skip') then
      return blocked('Save a clean personal best in clear air first.')
    end
    a.target = b.timeMs
    if i == 11 then
      a.reference = sector(b, a.from, a.to)
      if not a.reference then return blocked('Missing data here on your best lap. Try another turn.') end
    end
  elseif i == 8 or i == 13 then
    local guided = app.support and app.support.stats.guidedMs
    if not finite(guided) or guided <= 0 then return blocked('Log three clean Guided laps in Progress first.') end
    if #corners == 0 then return blocked('No measured turns on this circuit.') end
    a.target = U.round(guided * 1.012)
    a.losses = {}
  end
  if a.solo then
    if not app.support then return blocked('Waiting for coaching controls.') end
    a.restore = app.support.choice
    app.support:select('solo')
  end
  self.active = a
  self.feedback = 'Start at the next timing line. Review your result in the pits.'
  return true
end

local function taper(lap, a)
  local peak, falling = 0, 0
  for j = a.from, a.apex do
    local value = lap.brake and lap.brake[j]
    if not finite(value) then return end
    if value > peak then peak = value end
    if peak >= .5 and j > a.from then
      local diff = value - lap.brake[j-1]
      if diff < -.01 then falling = falling + 1 end
      if diff > .05 and falling > 0 then return false end
      if value < .1 then return falling >= 3 end
    end
  end
  return false
end

local plans = { 'Early', 'Middle', 'Late' }
School.plans = plans
local function speed(v, app)
  if app.settings and app.settings.mph then return fmt('%.1f mph', v * .621371) end
  return fmt('%.1f km/h', v)
end

-- Outcome, driver-facing evidence and optional measurement. nil = skip,
-- false = attempt missed the stated target, true = keep this attempt.
local function evaluate(app, lap, a)
  local i = a.id
  local prev = a.samples[a.count]
  if i == 12 then return true, U.formatLap(lap.timeMs) .. ' clean.' end
  if i == 10 then
    return lap.timeMs < a.target, fmt('%s   %s s against your frozen best.', U.formatLap(lap.timeMs), U.formatDelta(lap.timeMs-a.target))
  end
  if i == 8 or i == 13 then
    local losses, seen = {}, 0
    -- A segment crossing the timing line needs Solo on both sides.
    -- Do not hide a recurring loss just because its data is incomplete.
    for k = 1, #app.track.corners do
      local r = (lap.turns and lap.turns[k]) or (lap.boundary and lap.boundary[k])
      if not r or r.valid == false or r.mixed or r.traffic or r.id == 'offTrack'
          or r.help ~= 'solo' or not finite(r.lossMs) then
        return nil, fmt('Waiting for clear Solo timing at T%d. Check your reference.', k)
      end
      seen = seen + 1
      if r.lossMs >= 500 then
        if i == 8 or a.losses[k] then return false, fmt('T%d lost %.2f s. Review this turn in Learn.', k, r.lossMs/1000) end
        losses[k] = true
      end
    end
    if lap.timeMs > a.target then return false, 'Outside the window by ' .. U.formatDelta(lap.timeMs - a.target) .. ' s.' end
    for k in pairs(losses) do a.losses[k] = true end
    return true, fmt('%s   %d turns measured.', U.formatLap(lap.timeMs), seen)
  end

  local r = sector(lap, a.from, a.to)
  if not r then return nil, 'Missing sector data. Try another clean lap.' end
  local measured = (lap.turns and lap.turns[a.k]) or (lap.boundary and lap.boundary[a.k])
  local detail = measured and measured.detail
  if measured and (measured.valid == false or measured.traffic or measured.id == 'offTrack') then
    return nil, 'No clear comparison here. Try again.'
  end
  local note = fmt('%.3f s   Exit %s.', r.ms/1000, speed(r.v, app))
  if i == 1 then
    r.apex = lap.v[a.apex]
    if not finite(r.apex) or r.apex <= 0 then return nil, 'Missing apex speed.' end
    return not prev or math.abs(r.apex-prev.apex) <= 3, 'Apex ' .. speed(r.apex, app) .. '.', r
  elseif i == 2 then
    r.marker = detail and detail.brakeRelM
    if not finite(r.marker) or detail.brakeClipped or measured.mixed then
      return nil, 'No measured braking point. Choose a clear braking zone.'
    end
    r.entry = detail.approachKmh or detail.brakeKmh
    if not finite(r.entry) or r.entry <= 0 then return nil,'No measured approach speed.' end
    local good = not prev or (math.abs(r.marker-prev.marker) <= 5 and math.abs(r.entry-prev.entry) <= 5)
    local peak
    for j=a.from,a.apex do
      local v = lap.brake and lap.brake[j]
      if finite(v) and v >= 0 and v <= 1 then peak = math.max(peak or 0, v) end
    end
    local more = peak and fmt(' Peak pedal %.0f%%.',100*peak) or ''
    return good, fmt('Brake onset %+.1f m from turn-in. Approach %s.', r.marker, speed(r.entry, app)) .. more, r
  elseif i == 3 then
    if prev and math.abs(r.entry - a.samples[1].entry) > 5 then return nil, 'Entry differed by over 5 km/h. Retry this line.' end
    return true, plans[a.count+1] .. ' plan   ' .. note, r
  elseif i == 4 then
    local hi, low = 0, false
    for j = a.from, a.to do
      local gas = lap.gas and lap.gas[j]
      if not finite(gas) then return nil, 'Missing throttle data.' end
      if gas < .2 then low = true end
      if low then
        if hi - gas >= .25 then return false, 'A second lift appeared. Try a later squeeze.' end
        hi = math.max(hi, gas)
      end
    end
    return low and hi >= .6, note, r
  elseif i == 5 then
    local ok = taper(lap, a)
    if ok == nil then return nil, 'Missing brake trace.' end
    return ok, ok and 'A smooth taper showed in the trace.' or 'Look for one gradual release.', r
  elseif i == 6 then
    local ok = not prev or (prev.ms-r.ms >= 80 and r.v >= prev.v-0.1)
    return ok, note, r
  elseif i == 9 then
    local lo, hi = r.v, r.v
    for _, sample in ipairs(a.samples) do lo, hi = math.min(lo, sample.v), math.max(hi, sample.v) end
    return hi-lo <= 2, 'Exit spread ' .. speed(hi-lo, app) .. '.', r
  elseif i == 11 then
    return r.ms <= a.reference.ms + 80 and r.v >= a.reference.v - 2, note, r
  end
end

function School:finish(app, lap)
  local a = self.active
  if not a or lap == a.starting or lap == a.pending or app.playbackHelp then return end
  if a.track ~= app.track or (a.solo and app.support.choice ~= 'solo') then self:cancel(app) return end
  a.starting, a.pending = nil, nil
  if not lap.complete or lap.mixed or lap.traffic or lap.help == 'memory'
      or (a.solo and (lap.help ~= 'solo' or lap.varied)) or lap.quality == 'traffic' or lap.quality == 'skip' then
    self.feedback = 'Skipped. Waiting for a complete, clear lap in the chosen mode.'
    return
  end
  if a.solo then
    for _, turn in pairs(lap.turns or {}) do
      if turn.help and turn.help ~= 'solo' then self.feedback = 'Skipped. Extra help used.' return end
    end
  end
  local ok, note, r
  if not lap.valid or lap.quality == 'invalid' then
    ok, note = false, 'Lap invalid. Start a fresh run.'
  elseif lap.quality == 'clean' and finite(lap.timeMs) and lap.timeMs > 0 then
    ok, note, r = evaluate(app, lap, a)
  else return end
  self.feedback = note
  if ok == nil then return end
  if not ok then
    -- Keep the first line as the fixed benchmark for the linked-turn test.
    if a.id ~= 6 or not r then a.samples, a.count, a.losses = {}, 0, {} end
    self.feedback = note .. (a.count == 0 and ' Count reset.' or ' Try again against the same split.')
    return
  end
  a.count = a.count + 1
  a.samples[a.count] = r or { ms = lap.timeMs }
  if a.count < School.chapters[a.id].need then return end
  local result = a.id == 3 and 'logged' or a.solo and 'solo' or 'practice'
  self.passed[a.id] = self.passed[a.id] == 'solo' and 'solo' or result
  self.feedback = (result == 'logged' and 'Three lines logged. ' or a.solo and 'Solo check complete. ' or 'Drill complete. ') .. note
  self.last = a
  self.active = nil
  restore(app, a)
  self:save()
end

function School:summary()
  local known, tested = 0, 0
  for i = 1, School.lessons do if self.known[i] then known = known + 1 end end
  for _ in pairs(self.passed) do tested = tested + 1 end
  local a = self.active
  if a then return fmt('%s   %d/%d clean attempts. %s', School.chapters[a.id].title, a.count,
    School.chapters[a.id].need, self.feedback or '') end
  return fmt('School   %d of 8 questions answered correctly. %d %s completed.', known, tested,
    tested == 1 and 'exercise' or 'exercises')
end

return School
