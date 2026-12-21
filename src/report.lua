-- Writes the session up as plain text: what was driven, where the time
-- goes, what the coach is working on. The file is meant to be read by a
-- person, or pasted to whoever is helping you. Pure logic: it only turns
-- the numbers it is given into lines.

local U = require('src/util')

local Report = {}

local function delta(ms) return ms and (U.formatDelta(ms) .. ' s') or '--' end

local function independence(add, s)
  local t = s.stats
  add()
  add('Driving solo  /  same car and track, including recent sessions')
  add('  At the next line   ' .. s.next:gsub('^%l', string.upper) .. '. ' .. s.reason)
  if t.attempts > 0 then
    add(string.format('  Clean Solo laps    %d of %d recent attempts', t.clean, t.attempts))
  else
    add('  No Solo attempts yet.')
  end
  if t.soloMs then
    add(string.format('  Last 3 clean Solo  %s median, %.3f s spread', U.formatLap(t.soloMs), t.spreadMs / 1000))
    local function compare(label, baseline)
      local d = t.soloMs - baseline
      local reading = math.abs(d) <= baseline * .001 and 'steady'
        or string.format('%.3f s %s', math.abs(d)/1000, d < 0 and 'faster' or 'slower')
      add('  ' .. label .. '  ' .. U.formatLap(baseline) .. ' median. Solo now ' .. reading .. '.')
    end
    if t.previousMs then
      compare('Previous 3 Solo  ', t.previousMs)
      add(string.format('  Previous spread    %.3f s', t.previousSpreadMs / 1000))
    else
      add(string.format('  %d more clean Solo laps needed for a trend.', 6 - t.soloN))
    end
    if t.guidedMs then compare('Last 3 Guided    ', t.guidedMs) end
  else
    add(string.format('  %d more clean Solo laps needed for a median.', 3 - t.soloN))
  end
  if s.split then add('  ' .. s.split.text) end
  add('  Traffic and skipped laps excluded. Compare similar tyres, fuel and conditions.')
end

-- d = {
--   version, track, car, date,
--   laps, valid, bestMs, benchLabel, benchMs, limitMs, level = { name, ratio },
--   skills = { { name, value } }, stages = { { name, line, done } },
--   focus = { corner, text, tries }, fixed = { { corner, fromMs, toMs } },
--   corners = { { name, typicalMs, cause, lastMs, bestMs, passes, steadyM } },
--   said = { { text, count } }, mistakes = { { title, count } },
--   grip = { lat = {}, brake = }, missing = { names }, lastError }
function Report.build(d)
  local out = {}
  local function add(text) out[#out + 1] = text or '' end
  add('No Notes session report')
  add(string.format('version %s   %s', tostring(d.version), tostring(d.date or '')))
  add(string.format('track %s   car %s', tostring(d.track), tostring(d.car)))
  add()
  add(string.format('Laps: %d, %d clean', d.laps or 0, d.valid or 0))
  if d.bestMs then add('Best lap: ' .. U.formatLap(d.bestMs)) end
  if d.benchMs then
    add(string.format('Benchmark: %s %s%s', tostring(d.benchLabel or 'none'), U.formatLap(d.benchMs),
      d.bestMs and ('   (you: ' .. delta(d.bestMs - d.benchMs) .. ')') or ''))
  else
    add('Benchmark: none yet')
  end
  if d.limitMs then add('Limit lap (estimate): ' .. U.formatLap(d.limitMs)) end
  if d.level then add(string.format('Pace level: %s, %.1f%% of the limit lap', d.level.name, d.level.ratio * 100)) end
  if d.licence then add('Licence: ' .. d.licence) end
  if d.stint then add(d.stint) end
  if d.support then independence(add, d.support) end
  if d.profile then add('  Driver   ' .. d.profile) end
  if d.check then add('  Check    ' .. d.check) end
  if d.school then add('  School   ' .. d.school) end
  if d.identity then add('  Profile  ' .. d.identity) end
  if d.predictions then add('  Reads    ' .. d.predictions) end
  if d.refresher then add('  Practice ' .. d.refresher) end

  if d.focus then
    add()
    local tries = d.focus.tries or 0
    add(string.format('Working on: %s. %s (%d %s)', d.focus.corner, d.focus.text or '', tries, tries == 1 and 'try' or 'tries'))
    if d.focus.proof then add('  Last pass: ' .. d.focus.proof) end
    if d.focus.goal then add('  Goal: ' .. d.focus.goal) end
  end
  if d.study then
    local r = d.study
    add()
    add(string.format('What to learn at %s  /  %s', r.name, r.title))
    if not r.incident then
      add(string.format('  %s, %s. Seen on %d of %d comparable passes.', r.reference, r.split, r.count, r.total))
    end
    add('  Observed    ' .. r.observed)
    add('  Why         ' .. r.why)
    add('  Try         ' .. r.experiment)
    add('  Check       ' .. r.check)
  end
  if d.fixed and #d.fixed > 0 then
    add()
    add('Sorted this session:')
    for _, f in ipairs(d.fixed) do
      local change = f.fromMs and (delta(f.fromMs) .. ' to ' .. delta(f.toMs)) or 'clean again'
      add('  ' .. f.corner .. '   ' .. change)
    end
  end
  if d.corners and #d.corners > 0 then
    add()
    add('Where the time goes (typical loss, biggest first):')
    for _, c in ipairs(d.corners) do
      local line = string.format('  %-4s %9s   %-28s last %s, best %s, %d passes', c.name, delta(c.typicalMs),
        c.cause or 'fine', delta(c.lastMs), delta(c.bestMs), c.passes or 0)
      if c.steadyM then line = line .. string.format(', brake point moves %d m', U.round(c.steadyM)) end
      add(line)
    end
  end
  if d.skills and #d.skills > 0 then
    add()
    add('Skills (0 to 100):')
    for _, s in ipairs(d.skills) do add(string.format('  %-16s %s', s.name, s.value and tostring(s.value) or '--')) end
  end
  if d.stages and #d.stages > 0 then
    add()
    add('Training steps:')
    for _, s in ipairs(d.stages) do add(string.format('  [%s] %s   %s', s.done and 'x' or ' ', s.name, s.line)) end
  end
  if d.said and #d.said > 0 then
    add()
    add('Said while driving:')
    for _, s in ipairs(d.said) do add(string.format('  %s x%d', s.text, s.count)) end
  end
  if d.arrival and (d.arrival.hot > 0 or d.arrival.off > 0) then
    local a = d.arrival
    add()
    add(string.format('Arriving too fast: %d warnings, %d of them ended off the road. %d offs in corners in all.', a.hot, a.hotOff, a.off))
    for _, r in ipairs(a.rows) do
      local line = string.format('  %-4s %d warnings, %d offs', r.name, r.hot, r.off)
      if r.offKmh then line = line .. string.format(', off at %d km/h', U.round(r.offKmh)) end
      if r.okKmh then line = line .. string.format(', made it at %d km/h', U.round(r.okKmh)) end
      add(line)
    end
  end
  if d.mistakes and #d.mistakes > 0 then
    add()
    add('Mistakes:')
    for _, m in ipairs(d.mistakes) do add(string.format('  %s x%d', m.title, m.count)) end
  end
  if d.grip then
    add()
    local lat = {}
    for i, v in ipairs(d.grip.lat or {}) do lat[i] = string.format('%.2f', v) end
    add(string.format('Grip seen: cornering %s g by speed range, braking %.2f g', table.concat(lat, ' / '), d.grip.brake or 0))
  end
  add()
  if d.missing and #d.missing > 0 then
    add('Game features missing on this CSP build: ' .. table.concat(d.missing, ', '))
  else
    add('Self-test: everything the app needs was found.')
  end
  if d.lastError then add('Last error: ' .. tostring(d.lastError)) end
  return table.concat(out, '\n') .. '\n'
end

return Report
