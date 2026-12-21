-- The panel you open in the pits: the coach's lesson plan and your numbers,
-- track map and corner list, teacher, laps, mistakes, settings, and
-- diagnostics (including the API self-test).

local G = require('src/gfx')
local S = require('src/strings')
local U = require('src/util')
local Sim = require('src/sim')
local Map = require('src/map')
local Voice = require('src/voice')
local Mistakes = require('src/mistakes')
local Markers = require('src/markers')
local Edges = require('src/edges')
local config = require('src/config')
local Practice = require('src/practice')
local Study = require('src/study')
local Recall = require('src/recall')
local Independence = require('src/independence')
local Support = require('src/support')

local Names = require('src/circuit_names')
local Driver = require('src/profile_panel')
local School = require('src/school_panel')
local Ask = require('src/engineer_panel')
local Diagnosis = require('src/diagnosis_panel')
local Portrait = require('src/identity_panel')
local ChallengePanel = require('src/challenges_panel')
local Refresher = require('src/plateau_panel')
local Panel = { tab = 'Coach' }
local TABS = { 'Coach', 'Learn', 'Progress', 'Driver', 'School', 'Ask' }
local MORE = { 'Track', 'Teacher', 'Laps', 'Mistakes', 'Settings', 'Diagnostics' }
Panel.TABS = TABS
local C = G.colors

local REASONS = {
  offtrack = 'more than two wheels left the track',
  pit = 'pit lane',
  jump = 'the car was moved',
  cut = 'the game marked it invalid',
  timing = 'timing data was incomplete',
}
Panel.REASONS = REASONS

local function line(text, color)
  if color and Sim.has['ui.textColored'] then
    ui.textColored(text, color)
  else
    ui.text(text)
  end
end

local function paragraph(text, widthPx)
  for _, l in ipairs(U.wrapText(text, math.max(20, math.floor(widthPx / 7.2)))) do
    ui.text(l)
  end
end

local function gap()
  if Sim.has['ui.offsetCursorY'] then ui.offsetCursorY(6) else ui.text(' ') end
end

local function speedText(kmh, mph)
  if mph then return string.format('%d mph', U.round(kmh * 0.621371)) end
  return string.format('%d km/h', U.round(kmh))
end

local function trackTab(app, W, openTab)
  if app.state == 'noline' then
    paragraph(S.status.noLine, W)
    return
  end
  if not app.track then
    ui.text(S.status.loading)
    return
  end
  if app.map and Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY'] then
    local cur = ui.getCursor()
    local h = math.min(320, math.max(160, W * 0.6))
    local highlight = app.card and app.card.ready and app.card.corner.index or nil
    Map.draw(app.map, cur.x, cur.y, W - cur.x * 2, h, app.car.x, app.car.z, highlight, 12)
    ui.offsetCursorY(h + 8)
  end
  line(string.format('%d corners, %.0f m. Colour shows how sharp each one is.',
    #app.track.corners, app.track.lengthM), C.dim)
  gap()
  if (app.track.namedCount or 0) > 0 then
    line(string.format('%d named turns   /   T numbers follow the detected line.',app.track.namedCount),C.cyan)
    paragraph('Names come from the active layout. A ~ marks an approximate guide name. Ask accepts a name or the T number.',W-24)
    if (app.car.speedKmh or 0)<=5 and Sim.has['ui.inputText'] then
      ui.text('Find a turn')
      local ok,value=pcall(ui.inputText,'##PaceCoachCornerSearch',app.turnSearch or '')
      if ok and type(value)=='string' then
        app.turnSearch=value:sub(1,80)
        if app.turnSearch~='' then
          ui.sameLine()
          if ui.button('Clear') then app.turnSearch='' end
        end
      end
    end
    gap()
  end
  local filter=(app.car.speedKmh or 0)<=5 and app.turnSearch or ''
  local matches=0
  for _, c in ipairs(app.track.corners) do
    if filter=='' or Names.includes(c,filter) then
      matches=matches+1
      local est = c.vTargetMs and ('about ' .. speedText(c.vTargetMs * 3.6, app.settings.mph)) or ''
      if c.nickname then
        local label=(c.nameSource == 'guide' and '~ ' or '') .. c.name
        if (app.car.speedKmh or 0)<=5 then
          if ui.button(label) then openTab('Learn',c.index) end
        else line(label,C.white) end
        if c.aliases then paragraph('Also called ' .. table.concat(c.aliases,' / '),W-24) end
      end
      line(string.format('%s   %s %s   radius %d m, turns %d deg   %s',
        c.tag or c.name, S.severityLower[c.severity], S.dirLower[c.dir],
        U.round(c.minRadiusM), U.round(c.angleDeg), est),
        G.severityColor[c.severity])
    end
  end
  if matches==0 and filter~='' then line('No matching turn here.',C.dim) end
  gap()
  paragraph('Speeds are cautious estimates. They rise as the app sees how much grip this car really has.', W)
end

local function gearText(gear)
  return S.gears[(tonumber(gear) or 0) + 2] or tostring(gear)
end

-- Pit board. Reserve one block in the native scrolling window, then draw
-- within it. Builds without cursor control keep plain text and buttons.
local L = S.practice
local function area(W)
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return end
  local cur = ui.getCursor()
  local w = W - 2 * cur.x - 12     -- leave the vertical scrollbar clear
  if w >= 300 then return cur.x, cur.y, w end
end

local function board(app, W, b)
  local x, y, w = area(W)
  local tag, title, action, goal = L.next, nil, nil, nil
  if b then
    title, action, goal = b.title, b.action, b.goal
  elseif not app.judged then
    tag, title, action, goal = L.first, L.sight, L.finish, L.ready
  else
    tag, title = L.free, L.noFocus
    action = app.settings.lessons and L.run or L.disabled
    local st = app.lesson:stage()
    goal = st and string.format(S.stage[st.id].line, st.have, st.need) or L.ready
  end
  if not x then
    line(title, C.yellow)
    paragraph(action, W)
    if b and b.proof then paragraph(b.proof, W) end
    line(goal, C.green)
    return
  end
  local right = x + w - 14
  local accent = b and G.severityColor[b.corner.severity] or C.yellow
  local h = b and b.proof and 156 or 128
  G.rect(x, y, x + w, y + h, C.cardBg, 6)
  G.mark(x + 16, y + 15, 1, accent)
  G.text(tag, 12, x + 40, y + 12, accent)
  if b and b.need then
    local dots = b.need * 17
    G.textRight(string.format('%d / %d', b.have, b.need), 13, right - dots - 5, y + 11, C.white)
    for i = 1, b.need do
      local dx = right - dots + i * 17 - 6
      G.dot(dx, y + 19, 5, i <= b.have and C.green or C.faint)
      if i > b.have then G.dot(dx, y + 19, 3.2, C.ink) end
    end
  end
  local tx = x + 14
  if b then
    G.cornerArrow(tx, y + 36, 31, b.corner.dir, b.corner.severity, accent)
    tx = tx + 42
  end
  G.text(title, G.fitSize(title, 23, right - tx), tx, y + 37, C.white)
  G.text(action, G.fitSize(action, 18, w - 28), x + 14, y + 72, C.white)
  if b and b.proof then
    G.text(L.result, 11, x + 14, y + 105, C.faint)
    G.text(b.proof, G.fitSize(b.proof, 14, w - 110), x + 94, y + 102, C.dim)
  end
  G.text(goal, G.fitSize(goal, 14, w - 28), x + 14, y + h - 28, C.green)
  ui.offsetCursorY(h + 4)

  y = y + h + 4
  G.rect(x, y, x + w, y + 56, C.tipBg, 5)
  local function value(offset, width, label, v, color)
    local left = x + w * offset + 13
    G.text(label, G.fitSize(label, 11, w * width - 18), left, y + 7, C.dim)
    G.text(v, G.fitSize(v, 20, w * width - 18), left, y + 23, color or C.white)
  end
  value(0, .20, L.laps, tostring(app.lapNumber))
  value(.20, .20, L.clean, tostring(app.validLaps or 0))
  value(.40, .24, L.streak, tostring(app.lesson.cleanStreak), C.green)
  value(.64, .36, L.best, U.formatLap(app.sessionBestMs))
  ui.offsetCursorY(65)
end

local function skillRow(id, score, W)
  local x, y, w = area(W)
  local value = score and tostring(score) or '--'
  if not x then line(S.skills[id] .. '   ' .. value, C.dim) return end
  local left, right = x + 132, x + w - 48
  G.text(S.skills[id], 14, x + 4, y, C.dim)
  G.rect(left, y + 6, right, y + 11, C.barBg, 2)
  if score and score > 0 then
    G.rect(left, y + 6, left + (right - left) * score / 100, y + 11,
      score >= 90 and C.green or C.cyan, 2)
  end
  G.textRight(value, 14, x + w - 5, y, score and C.white or C.faint)
  ui.offsetCursorY(22)
end

local function historyLine(index, entry, previous)
  local parts = { 'Session ' .. index }
  local date = Sim.dateText(entry.at)
  if date then parts[#parts + 1] = date end
  if entry.best then
    local text = 'best ' .. U.formatLap(entry.best)
    if previous and previous.best then
      text = text .. ' (' .. U.formatDelta(entry.best - previous.best) .. ')'
    end
    parts[#parts + 1] = text
  end
  if entry.best and entry.bench then
    parts[#parts + 1] = U.formatDelta(entry.best - entry.bench) .. ' s to the benchmark'
  end
  if entry.pace then parts[#parts + 1] = string.format('%.1f%% of the limit', entry.pace / 10) end
  if entry.laps then
    parts[#parts + 1] = string.format('%d laps, %d clean', entry.laps, entry.valid or 0)
  end
  return table.concat(parts, '   ')
end

-- Speed through corner k on the last pass, against the benchmark: the
-- picture a coach would put in front of you. Red strips underneath show
-- where each of the two was on the brake.
local trace = {}
local function traceChart(app, k, W)
  local plan = app.coachPlan
  local ref, got = plan and plan.exitSlices[k], app.lastPass and app.lastPass[k]
  if not (ref and got and Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return end
  local x0, y0, w = area(W)
  if not x0 then return end
  local h = 132
  local count = math.min(ref.count, got.count)
  local total = ref.dist[count]
  if w < 160 or count < 8 or not total or total <= 0 then return end
  local vmin, vmax = math.huge, -math.huge
  for j = 1, count do
    vmin = math.min(vmin, ref.v[j], got.v[j])
    vmax = math.max(vmax, ref.v[j], got.v[j])
  end
  if vmax - vmin < 1 then vmax = vmin + 1 end
  G.rect(x0, y0, x0 + w, y0 + h, C.cardBg, 4)
  local left, right, top, bottom = x0 + 12, x0 + w - 12, y0 + 30, y0 + h - 24
  for i = 0, 4 do
    local x = left + (right - left) * i / 4
    G.line(x, top, x, bottom, C.barBg)
  end
  G.line(left, (top+bottom)/2, right, (top+bottom)/2, C.barBg)
  local tg = plan.exitTargets[k]
  if tg and tg.minJ and ref.dist[tg.minJ] then
    local x = left + (right-left) * ref.dist[tg.minJ] / total
    G.line(x, top, x, bottom, C.faint)
    G.dot(x, bottom, 2, C.cyan)
  end
  local step = math.max(1, math.floor(count / 110))
  local function line(sl, color, thickness)
    local n = 0
    for sample = 1, count + step - 1, step do
      local j = math.min(count, sample)
      n = n + 1
      trace[n * 2 - 1] = left + (right - left) * sl.dist[j] / total
      trace[n * 2] = bottom - (bottom - top) * (sl.v[j] - vmin) / (vmax - vmin)
    end
    G.polyline(trace, n, color, thickness, false)
  end
  local function brakes(sl, y, color)
    for j = 1, count - step, step do
      if sl.brake[j] > 0.1 then
        G.rect(left + (right - left) * sl.dist[j] / total, y,
          left + (right - left) * sl.dist[math.min(count, j + step)] / total, y + 3, color, 0)
      end
    end
  end
  line(ref, C.cyan, 1.5)
  line(got, C.white, 2)
  brakes(ref, y0 + h - 12, C.pedalDimRed)
  brakes(got, y0 + h - 7, C.red)
  local name = app.track.corners[k] and app.track.corners[k].name or ''
  local caption = string.format('%s speed: white you, blue %s', name, S.benchmark[app.coachLabel] or 'benchmark')
  local mph = app.settings.mph
  local range = string.format('%d to %s', U.round(vmin * (mph and .621371 or 1)), speedText(vmax, mph))
  G.text(caption, G.fitSize(caption, 12, w - 158), left, y0 + 7, C.dim)
  G.textRight(range, G.fitSize(range, 12, 126), right, y0 + 7, C.white)
  ui.offsetCursorY(h + 8)
end

-- The Learn tab stays in the pits. Keep its long explanation off the HUD.
-- Allocate space from the measured text so the same card works on a small
-- panel and in CSP builds without the optional DWrite measurement API.
local function teachCard(W, r)
  local x, y, w = area(W)
  local accent = r.improved and C.green or C.yellow
  local source
  if r.incident then
    source = r.count == 1 and 'CAR SIGNAL' or (r.count .. ' LAPS WITH THIS SIGNAL')
  else
    source = string.format('%d OF %d PASSES   /   %s', r.count, r.total, r.reference:upper())
  end
  local label = r.improved and 'WHAT CHANGED' or 'WHAT HAPPENED'
  local rows = {
    { label, r.observed, accent }, { 'WHY IT MATTERS', r.why, C.dim },
    { (r.confirm or r.improved) and 'WHAT TO REPEAT' or 'TRY ONE CHANGE', r.experiment, C.cyan }, { 'CHECK IT', r.check, C.green },
  }
  if not x then
    line(r.name .. '   ' .. r.title, accent)
    line(source, C.dim)
    for _, row in ipairs(rows) do line(row[1], row[3]) paragraph(row[2], W - 26) end
    return
  end
  local h = 70
  for _, row in ipairs(rows) do
    local lines, buf = {}, ''
    for word in row[2]:gmatch('%S+') do
      local candidate = buf == '' and word or (buf .. ' ' .. word)
      if buf ~= '' and G.textWidth(candidate, 15) > w - 42 then
        lines[#lines + 1], buf = buf, word
      else
        buf = candidate
      end
    end
    lines[#lines + 1] = buf
    row.lines, row.y = lines, y + h
    h = h + 34 + 19 * #lines
  end
  G.rect(x, y, x + w, y + h + 4, C.cardBg, 6)
  G.mark(x + 17, y + 15, 1, accent)
  G.text(r.name, 14, x + 42, y + 11, C.white)
  G.textRight(source, G.fitSize(source, 11, w - 116), x + w - 16, y + 13, C.dim)
  G.text(r.title, G.fitSize(r.title, 24, w - 32), x + 15, y + 32, C.white)
  for i, row in ipairs(rows) do
    local top = row.y
    if i == 3 then
      G.rect(x + 5, top - 4, x + w - 5, rows[4].y - 7, C.focusBg, 4)
      G.rect(x + 5, top + 1, x + 8, rows[4].y - 12, C.cyan, 1)
    end
    G.text(row[1], 11, x + 16, top + 3, row[3])
    for j, text in ipairs(row.lines) do
      G.text(text, G.fitSize(text, 15, w - 36), x + 16, top + j * 19, i == 2 and C.dim or C.white)
    end
  end
  ui.offsetCursorY(h + 14)
end

local function openLesson(app, k, source)
  Panel.tab, Panel.studyTrack, Panel.studyTurn, Panel.studySource = 'Learn', app.track, k, source
end

local function memoryResult(app, W)
  local r = app.recallResult
  if not r then return end
  if not r.answer then
    paragraph(r.note, W - 24)
  elseif not r.choice then
    line('MEMORY LAP   /   ' .. r.name, C.yellow)
    paragraph('How did your exit feel compared with your saved best?', W - 24)
    local mph = app.settings.mph
    line(string.format('Close means within %.1f %s.', config.recall.closeKmh * (mph and .621371 or 1),
      mph and 'mph' or 'km/h'), C.dim)
    for i, choice in ipairs({ 'Slower', 'Close', 'Faster', 'Reveal' }) do
      if i > 1 then ui.sameLine() end
      if ui.button(choice) then Recall.answer(r, choice:lower()) end
    end
    if not r.choice then return true end
  end
  if r.choice then
    local hit = r.choice == r.answer
    local title = r.choice == 'reveal' and 'YOUR RESULT' or hit and 'GOOD READ' or 'CHECK YOUR FEEL'
    line(title .. '   /   ' .. r.name .. '   /   ' .. r.answer:upper(), hit and C.green or C.yellow)
    local numbers, nextTry = Recall.summary(r, app.settings.mph)
    paragraph(numbers, W - 24)
    paragraph(nextTry, W - 24)
  end
  if ui.button('Close debrief') then app.recallResult = nil end
  gap()
end

local function learnTab(app, W)
  if app.state == 'noline' then paragraph(S.status.noLine, W) return end
  if not (app.track and app.lesson) then line(S.status.loading) return end
  local corners = app.track.corners
  if #corners == 0 then paragraph(S.status.noCorners, W) return end
  if Panel.studyTrack ~= app.track then openLesson(app, nil) end
  if app.recall then
    local r = app.recall
    line(r.name .. (r.active and '   /   MEMORY LAP' or '   /   STARTS AT THE LINE'), C.yellow)
    paragraph('Drive by feel for one lap. Direction calls and the spotter stay on if enabled. ' ..
      'Your usual cues return at the line. Look here afterwards to check your exit.', W - 24)
    if ui.button('Cancel memory lap') then Recall.cancel(app) end
    return
  end
  if memoryResult(app, W) then return end
  local previous = Study.previous(app)
  if previous and app.lapNumber == 0 then
    line('FROM LAST SESSION   /   ' .. previous.name .. '   ' .. previous.title, C.yellow)
    paragraph(previous.question, W - 24)
    if ui.button('Revisit ' .. previous.name) then openLesson(app, previous.k) end
    gap()
  end
  local k = Panel.studyTurn or Study.suggest(app)
  if ui.button(L.previous) then openLesson(app, U.wrapIndex(k - 1, #corners)) end
  ui.sameLine()
  if ui.button(L.following) then openLesson(app, U.wrapIndex(k + 1, #corners)) end
  if Panel.studyTurn then
    ui.sameLine()
    if ui.button('Coach pick') then openLesson(app, nil) end
  end
  k = Panel.studyTurn or k
  local c = corners[k]
  local r, both = Study.review(app, k, Panel.studySource)
  if r then
    teachCard(W, r)
    if both then
      if ui.button(r.incident and 'See timing evidence' or 'See car signals') then
        openLesson(app, k, r.incident and 'timing' or 'incident')
      end
      gap()
    end
  else
    line(c.name .. '   /   ' .. S.severity[c.severity] .. ' ' .. S.dir[c.dir], C.yellow)
    paragraph('Start by picking a fixed landmark near turn-in. Where do you first see the exit? ' ..
      'Try spotting it on two approaches. A clear pass or a detected incident gives us more to review.', W - 24)
    gap()
  end
  line('MEMORY LAP   /   ' .. c.name, C.cyan)
  if not app.best then
    paragraph('Save a clean lap first. Then try the same turn without prompts and check how the exit felt.', W - 24)
  elseif app.settings.repeatCorner then
    paragraph('Stop corner repeat to try a complete lap from memory.', W - 24)
  else
    paragraph('One lap from the next timing line without the coach, brake cues, line, cones or ghost. ' ..
      'Compare your ' .. c.name .. ' exit with your saved best afterwards.', W - 24)
    if ui.button('Try a memory lap') and not Recall.arm(app, k) then
      app.recallResult = { note = 'No reliable exit speed for this turn. Pick a different corner.' }
    end
  end
  local res = app.cornerResults[k]
  if res and res.verdict and not res.traffic and res.id ~= 'offTrack' and res.reference == app.referenceNumber then
    gap()
    traceChart(app, k, W)
  end
end

-- A driver can investigate a different corner without changing the
-- lesson, the driving line or the target of an active repeat.
local function review(app, W, f)
  local corners = app.track.corners
  if #corners == 0 then return end
  if Panel.reviewTrack ~= app.track then
    Panel.reviewTrack, Panel.reviewTurn = app.track, nil
  end
  local k = Panel.reviewTurn or (f and f.k) or 1
  if Sim.has['ui.button'] and Sim.has['ui.sameLine'] then
    if ui.button(L.previous) then Panel.reviewTurn = U.wrapIndex(k - 1, #corners) end
    ui.sameLine()
    if ui.button(L.following) then Panel.reviewTurn = U.wrapIndex(k + 1, #corners) end
    if Panel.reviewTurn and f then
      ui.sameLine()
      if ui.button(L.follow) then Panel.reviewTurn = nil end
    end
    k = Panel.reviewTurn or (f and f.k) or 1
  end
  local c, r = corners[k], app.cornerResults[k]
  line(string.format('%s   /   %s %s %s', L.review, c.name, S.severityLower[c.severity],
    S.dirLower[c.dir]), C.dim)
  if not r then line(L.none, C.dim) return end
  local usable = r.verdict and not r.traffic and r.id ~= 'offTrack'
  if not usable or not f or k ~= f.k then
    local proof = Practice.evidence(r, app.settings.mph)
    if proof then paragraph(proof, W) end
  end
  if usable then
    if (not f or k ~= f.k) and r.text then paragraph(r.text, W) end
    traceChart(app, k, W)
  end
  local passes = app.lesson.corners[k].passes
  if #passes == 0 then return end
  local x, y, w = area(W)
  local recent = {}
  for i = math.max(1, #passes - 5), #passes do
    local pass = passes[i]
    recent[#recent + 1] = pass.id == 'offTrack' and 'OUT' or U.formatDelta(pass.lossMs)
  end
  line(L.recent .. '  /  ' .. (S.benchmark[app.coachLabel] or 'benchmark') .. '  (s)', C.dim)
  if not x then line(table.concat(recent, '   ')) return end
  x, y, w = area(W)
  local width = w / 6
  for i, t in ipairs(recent) do
    local left = x + (i - 1) * width
    local color = t == 'OUT' and C.orange or (tonumber(t) or 0) < 0 and C.green or C.white
    G.rect(left, y, left + width - 3, y + 30, C.cardBg, 3)
    G.textCenter(t, G.fitSize(t, 15, width - 10), left + width / 2 - 1, y + 5, color)
    if i == #recent then G.rect(left + 3, y + 28, left + width - 6, y + 30, C.yellow) end
  end
  ui.offsetCursorY(38)
end

local function coachTab(app, W)
  local lesson = app.lesson
  if app.state == 'noline' then
    paragraph(S.status.noLine, W)
    return
  end
  if not (app.track and lesson) then
    ui.text(S.status.loading)
    return
  end
  local corners = app.track.corners

  if app.recall or (app.recallResult and not app.recallResult.choice) then
    if ui.button(app.recall and 'Memory lap details' or 'Review memory lap') then Panel.tab = 'Learn' end
    if app.recall and app.recall.active then return end
  end
  local brief = Practice.brief(app)
  board(app, W, brief)
  Independence.summary(app, W)
  local activity = app.profile and app.profile.active and app.profile or app.school and app.school.active and app.school
  if activity then
    paragraph(activity:summary(), W - 26)
  elseif (app.car.speedKmh or 0) <= 5 then
    local last = app.laps[#app.laps]
    if last then
      local focus = app.fade and app.fade.worst
      line(string.format('LAP %d    /    %s    /    %s',last.number,
        Support.names[last.help] or 'Untimed', U.formatLap(last.timeMs)), C.white)
      if last.quality ~= 'clean' then
        paragraph('Excluded from pace comparisons. ' .. (REASONS[last.reason] or
          (last.quality == 'traffic' and 'Traffic interrupted this lap.' or 'Help or timing changed on this lap.')), W - 26)
      elseif focus then
        paragraph(string.format('T%d still needs a clean repeat. Open Learn to see the last attempt.',focus), W - 26)
      elseif last.help == 'solo' then
        paragraph('You brought it home unaided. Progress compares your clean Solo runs.',W - 26)
      end
    elseif app.school then
      paragraph(app.school:summary(), W - 26)
    end
  end
  local previous = app.lapNumber == 0 and Study.previous(app)
  if previous then
    line('Last session   /   ' .. previous.name .. '   ' .. previous.title, C.yellow)
    paragraph(previous.question, W - 24)
  end
  if #corners > 0 and ui.button(brief and 'Why this corner?' or 'Learn from my laps') then
    openLesson(app, brief and brief.corner.index or nil)
  end
  -- What is switched on so far, and what the next step unlocks.
  if not app.judged then
    line(S.status.stepsTitle, C.dim)
    paragraph('1. ' .. S.status.step1, W - 26)
    paragraph('2. ' .. S.status.step2, W - 26)
    paragraph('3. ' .. S.status.step3, W - 26)
    ui.text(string.format(S.status.lineStatus, tostring(Markers.status)))
    gap()
    line('No lesson plan yet.', C.dim)
    paragraph(S.lesson.noBenchmark, W)
  else
    line('Coaching against ' .. (S.who[app.coachLabel] or 'the benchmark')
      .. '   ' .. U.formatLap(app.coachPlan.lap.timeMs), C.green)
    local f = lesson.focus
    if app.settings.lessons and f and corners[f.k] then
      local c = corners[f.k]
      line(L.technique, C.dim)
      if f.streak > 0 then
        paragraph(L.repeatHow, W - 26)
      else
        for _, how in ipairs(S.howto[f.id] or {}) do paragraph('- ' .. how, W - 26) end
      end
      local marker = lesson:brakeTargetM(f.k)
      if marker then
        ui.text(marker >= 1 and string.format(S.drill.marker, c.name, U.round(marker))
          or string.format(S.drill.markerAt, c.name))
      end
      -- Corner repeat: go back and try this corner again, without the lap.
      if Sim.has['ui.button'] then
        local on = app.settings.repeatCorner == true
        if ui.button(on and 'Stop repeating this corner' or 'Repeat this corner') then
          app.settings.repeatCorner = not on
        end
        local drill = app.drill
        if on and drill and drill.attempts > 0 then
          ui.text(string.format(S.drill.try, drill.attempts)
            .. (drill.best and ('   ' .. string.format(S.drill.best, U.formatDelta(drill.best))) or ''))
        elseif not on and not Sim.canRepeat() then
          line(S.drill.unavailable, C.dim)
        end
      end
    end
    gap()
    review(app, W, app.settings.lessons and f or nil)
    gap()
    if #lesson.fixed > 0 then
      local parts = {}
      for _, done in ipairs(lesson.fixed) do
        local result = done.fromMs and (U.formatDelta(done.fromMs) .. ' to ' .. U.formatDelta(done.toMs) .. ' s')
          or L.cleanFinish
        parts[#parts + 1] = (corners[done.k] and corners[done.k].name or '?') .. ' (' .. result .. ')'
      end
      paragraph('Fixed this session: ' .. table.concat(parts, ', '), W - 24)
    end
    gap()

    local lic = app.licence
    if lic then
      line(string.format(S.licence.holds, S.licence[lic.id]), C.yellow)
      if lic.next then
        ui.text(string.format(S.licence.forNext, S.licence[lic.next.id]))
        for _, r in ipairs(lic.next.reqs) do
          local text
          if r.key == 'pace' then
            text = string.format(S.licence.pace, (r.need - 1) * 100, r.have and string.format('%.1f%%', (r.have - 1) * 100) or 'not measured')
          else
            text = string.format(S.licence[r.key], math.min(r.have, r.need), r.need)
          end
          line((r.done and '  [x] ' or '  [ ] ') .. text, r.done and C.green or C.white)
        end
      else
        ui.text(S.licence.top)
      end
      if app.stint then
        ui.text(string.format(S.stint.line, app.stint.streak, app.stint.bestStreak, app.stint.clean, app.stint.bestClean))
      end
      paragraph(S.licence.why, W - 24)
      gap()
    end
    local tier = S.tier[app.tier or 1]
    if tier then
      ui.text(string.format(S.tier.title, app.tier or 1, tier.name))
      paragraph(tier.line, W - 24)
    end
    local level = app.level
    if level and app.limitLap then
      line(string.format(S.level.line, S.level[level.id], level.ratio * 100, U.formatLap(app.limitLap.timeMs)), C.cyan)
      if level.nextId then
        ui.text(string.format(S.level.next, S.level[level.nextId], level.nextMs / 1000))
      else
        paragraph(S.level.top, W - 24)
      end
      paragraph(S.level.why, W - 24)
    end
    gap()
    line('Training steps', C.dim)
    for i, st in ipairs(lesson:stages()) do
      local def = S.stage[st.id]
      line(string.format('%s %d. %s   %s', st.done and '[x]' or '[ ]', i, def.name,
        string.format(def.line, st.have, st.need)), st.done and C.green or C.white)
    end
    gap()

    line('Skills, against ' .. (S.who[app.coachLabel] or 'the benchmark'), C.dim)
    local skills = lesson:skills()
    for _, id in ipairs(S.skills.order) do
      skillRow(id, skills[id], W)
    end
    gap()

    local ideal = lesson:ideal()
    if ideal then
      local text = S.lesson.ideal .. '  ' .. U.formatLap(ideal)
      if app.best then text = text .. '   ' .. U.formatDelta(ideal - app.best.timeMs) .. ' s to your best' end
      ui.text(text)
      line('(' .. S.lesson.idealWhy .. ')', C.dim)
    end
    local cons = lesson:consistency()
    if cons then
      ui.text(string.format('Last %d clean laps: %.2f s between fastest and slowest', cons.laps, cons.spreadMs / 1000))
    end
    if ideal or cons then gap() end

    line('Where the time goes (typical loss, biggest first)', C.dim)
    local rows = lesson:ranking()
    if #rows == 0 then line('Nothing driven yet.', C.faint) end
    for _, row in ipairs(rows) do
      local c = corners[row.k]
      local cause = row.id and S.remedy[row.id] and S.remedy[row.id].short or 'fine'
      local color = C.white
      if f and f.k == row.k then
        color = C.cyan
      elseif row.typicalMs and row.typicalMs < config.lesson.minFocusMs then
        color = C.green
      end
      local text = string.format('%s   %s s   %s   (last %s, best %s, %d passes)', c and c.name or '?',
        U.formatDelta(row.typicalMs), cause, U.formatDelta(row.lastMs), U.formatDelta(row.bestMs), row.passes)
      if row.steady and row.steady.brakeM >= config.lesson.steadyBrakeM then
        text = text .. string.format('   brake point moves %d m', U.round(row.steady.brakeM))
      end
      if #text * 7.2 > W - 30 then paragraph(text, W - 30) else line(text, color) end
    end
    local said = {}
    for id, count in pairs(app.liveCounts) do
      said[#said + 1] = string.format('%s x%d', S.live[id].text:lower(), count)
    end
    if #said > 0 then
      table.sort(said)
      gap()
      line('Said while you drove', C.dim)
      paragraph(table.concat(said, ', '), W)
    end
  end

  if app.reportSaved and app.reference then
    gap()
    line('A report of this session is written after every lap:', C.dim)
    paragraph(app.reference:reportPath(app.trackId, app.carId), W)
  end
  gap()
  line('Sessions with this car and track', C.dim)
  local history = app.history
  if #history == 0 then
    line('This is the first one.', C.faint)
  else
    for i = math.max(1, #history - 7), #history do
      paragraph(historyLine(i, history[i], history[i - 1]), W - 24)
    end
  end
end

local function updateStatus(app)
  local u = app.updater
  if not u then return S.update.idle end
  local state = u.state
  if state == 'idle' then return app.settings.autoCheck and S.update.idle or S.update.off end
  if state == 'available' then return string.format(S.update.available, u.remote.version) end
  if state == 'downloading' then return string.format(S.update.downloading, math.min(u.progress + 1, u.total), u.total) end
  if state == 'done' then return string.format(S.update.done, tostring(u.installed)) end
  if state == 'failed' then return string.format(S.update.failed, tostring(u.error)) end
  return S.update[state] or state
end
Panel.updateStatus = updateStatus

local function teacherTab(app, W)
  local label, bench = app.benchLabel, app.benchmark
  if bench then
    line('Benchmark: ' .. (S.benchmark[label] or tostring(label)) .. '   ' .. U.formatLap(bench.timeMs), C.green)
    if bench.pedals == 'derived' or (label == 'teacher' and app.teacherDerived) then
      paragraph('Its pedals were worked out from its speed, because the game did not provide them.', W)
    end
    if app.best and bench ~= app.best then
      ui.text('Your best ' .. U.formatLap(app.best.timeMs) .. '   gap '
        .. U.formatDelta(app.best.timeMs - bench.timeMs) .. ' s')
    end
    if label == 'limit' then paragraph(S.status.teacherBeaten, W) end
  else
    line('No teacher lap yet.', C.orange)
    paragraph('To get one, start a session with one to three AI opponents in the same car as you '
      .. '(in Content Manager: Drive, then a Weekend, Race or Track Day with opponents). '
      .. 'The app records their laps while you drive and keeps the fastest clean one. '
      .. 'It usually needs one or two of their laps.', W)
    paragraph('Until then the brake cue is a cautious estimate from the shape of the track'
      .. (app.ownPlan and ', and corner feedback compares you with your own best lap.' or '.'), W)
  end
  gap()
  line(string.format('Watching %d other car(s) of this model. Clean laps seen: %d.',
    #app.others, app.teacher and app.teacher.lapsSeen or 0), C.dim)
  ui.text('Line on the track: ' .. tostring(Markers.status))
  gap()
  local plan = app.coachPlan
  if not (plan and app.track) then return end

  line('Your last pass through each corner, against ' .. (S.benchmark[app.coachLabel] or 'the benchmark'), C.dim)
  local total, counted = 0, 0
  for k, c in ipairs(app.track.corners) do
    local res = app.cornerResults[k]
    if res and (res.traffic or res.id == 'offTrack' or not res.verdict) then
      line(c.name .. '   ' .. (Practice.evidence(res, app.settings.mph) or '--'), C.dim)
    elseif res then
      total, counted = total + res.lossMs, counted + 1
      line(string.format('%s   %s s   %s', c.name, U.formatDelta(res.lossMs), res.text or 'Fine.'),
        res.good and C.green or C.white)
    else
      line(c.name .. '   not driven yet', C.faint)
    end
  end
  if counted > 0 then
    ui.text(string.format('Total over %d corner(s): %s s', counted, U.formatDelta(total)))
  end
  gap()
  line('Targets from the benchmark', C.dim)
  for k, c in ipairs(app.track.corners) do
    local tg = plan.targets[k]
    if tg then
      local brake = 'no braking'
      if tg.brakeRelM and tg.brakeRelM < 0 then
        brake = string.format('brake %d m before the corner', U.round(-tg.brakeRelM))
      elseif tg.brakeRelM then
        brake = string.format('brake %d m into the corner', U.round(tg.brakeRelM))
      end
      ui.text(string.format('%s   %s, %s gear, %s', c.name, brake, gearText(tg.gear),
        speedText(tg.minKmh, app.settings.mph)))
    end
  end
end

-- Display what each turn has earned independently of session overrides.
local function cornerBoard(app, W)
  local fade = app.fade
  if not fade or #fade.turns == 0 then return end
  local x,y,w = area(W)
  line('AUTO   /   CORNERS', C.cyan)
  if not x then
    for i in ipairs(fade.turns) do line('T' .. i .. '   ' .. fade:label(i)) end
  else
    x,y,w = area(W)
    local columns = math.max(2,math.floor(w / 112))
    local width = w / columns
    for i,t in ipairs(fade.turns) do
      local l = x + (i-1)%columns*width
      local top = y + math.floor((i-1)/columns)*52
      local label = fade:label(i)
      local color = t.misses > 0 and C.yellow or label == 'Held solo' and C.green or C.cyan
      G.rect(l,top,l+width-4,top+48,C.cardBg,4)
      G.text('T'..i,12,l+9,top+5,C.dim)
      for j=1,4 do
        local r = l+width-15-(4-j)*10
        G.rect(r-6,top+11,r+1,top+14,j <= t.level and color or C.faint,1)
      end
      G.text(label,14,l+9,top+23,color)
    end
    ui.offsetCursorY(math.ceil(#fade.turns/columns)*52+4)
  end
  paragraph('Two good passes earn a quieter corner. Held solo means you repeated it twice with no prompts at that turn.', W - 24)
  gap()
end

local function progressTab(app, W)
  local s = app.support
  if not s then line(S.status.loading) return end
  Independence.draw(app, W)
  if s.split and app.track and app.track.corners[s.split.k] then
    paragraph(s.split.text, W - 24)
    if (app.car.speedKmh or 0) <= 5 or s.mode ~= 'solo' then
      if ui.button('Review T' .. s.split.k .. ' in Learn') then openLesson(app, s.split.k) end
    end
    gap()
  end
  cornerBoard(app, W)
  if app.plateau and app.plateau.active then
    paragraph('Finish the refresher or stop it in Coach to change modes.',W-24)
    return
  end
  if (app.profile and app.profile.active) or (app.school and app.school.active and app.school.active.solo) then
    paragraph('Finish the current Solo exercise or cancel it in Driver or School to change modes.',W - 24)
    return
  end
  line('COACHING   /   THIS SESSION', C.cyan)
  for i, choice in ipairs({ 'auto', 'guided', 'solo' }) do
    if i > 1 then ui.sameLine() end
    local title = Support.names[choice] or 'Auto'
    if ui.button(s.choice == choice and ('[ ' .. title .. ' ]') or title) then
      s:select(choice)
      -- A parked driver can leave the pits already in Solo. Never relabel
      -- a partially driven lap. Mid-lap changes still wait for the line.
      local lap = app.recorder and app.recorder.lap
      if lap and (lap.filled or 0) == 0 and (app.car.speedKmh or 0) <= 1
          and not app.pendingLap and not app.recall and not app.settings.repeatCorner
          and not app.playbackHelp then
        s:startLap(lap,false,false)
        if app.fade then app.fade:plan(lap,nil,#s.rows<3) end
        app.cueMode = lap.help
        Voice.setMode(app.cueMode)
        app.tip,app.liveCue = nil,nil
      end
    end
  end
  gap()
  if app.settings.repeatCorner then
    paragraph('Corner repeat uses Guided. Stop repeating to resume normal laps.', W - 24)
  elseif app.recall then
    paragraph('Memory Lap takes priority. Your chosen mode resumes afterwards.', W - 24)
  else
    paragraph('Changes start at the line. Auto checks pace and each turn. Laps with different levels of help are marked Adaptive.', W - 24)
  end
  if app.progressSaved == false or not app.progressPath then
    paragraph('Progress is available for this session only. Check data storage and the car and track IDs.', W - 24)
  end
  paragraph('Guided uses your usual settings. Light keeps directions and brake cues. Route keeps directions. Solo leaves only the spotter if enabled.', W - 24)
  paragraph('Only Solo counts as unassisted practice. Compare similar tyres, fuel and conditions. Other driving aids are outside this check.', W - 24)
end

local function lapsTab(app, W)
  if app.best then
    line('Best lap  ' .. U.formatLap(app.best.timeMs), C.green)
  else
    paragraph('No reference lap yet. Complete one clean lap (no more than two wheels off the track) and it becomes your reference.', W)
  end
  gap()
  if #app.laps == 0 then
    line('No laps this session yet.', C.dim)
    return
  end
  for i = #app.laps, 1, -1 do
    local lap = app.laps[i]
    local text = string.format('Lap %d   %s   %s', lap.number, U.formatLap(lap.timeMs), Support.names[lap.help] or '')
    if lap.quality == 'traffic' then text = text .. '   Traffic' end
    if lap.quality == 'skip' then text = text .. '   Skipped' end
    if lap.valid then
      if app.best and lap.timeMs > app.best.timeMs then
        text = text .. '   ' .. U.formatDelta(lap.timeMs - app.best.timeMs)
      end
      line(text, C.white)
    else
      line(text .. '   does not count: ' .. (REASONS[lap.reason] or tostring(lap.reason)), C.dim)
    end
  end
end

local function mistakesTab(app, W)
  local signal = app.incidents and app.incidents:review(nil, Study.lap(app))
  if signal then
    local c = app.track.corners[signal.k]
    line(c.name .. '   /   ' .. signal.title, C.cyan)
    paragraph(signal.observed, W - 26)
    if ui.button('Study ' .. c.name) then openLesson(app, c.index, 'incident') end
    gap()
    line('All detections this session', C.dim)
  end
  local any = false
  for _, id in ipairs(Mistakes.PRIORITY) do
    local count = app.mistakeCounts[id]
    if count then
      any = true
      line(string.format('%s   x%d', S.tips[id].title, count), C.yellow)
      paragraph(S.tips[id].why, W)
      gap()
    end
  end
  if not any then
    paragraph('Nothing recorded yet. Mistakes such as locked brakes, wheelspin or running off the track are listed here with a short explanation.', W)
    return
  end
  line('Where they happened', C.dim)
  local names = {}
  for name in pairs(app.cornerMistakes) do names[#names + 1] = name end
  table.sort(names, function(a, b)
    return (tonumber(a:match('%d+')) or 0) < (tonumber(b:match('%d+')) or 0)
  end)
  for _, name in ipairs(names) do
    local parts = {}
    for _, id in ipairs(Mistakes.PRIORITY) do
      local count = app.cornerMistakes[name][id]
      if count then parts[#parts + 1] = string.format('%s x%d', S.tips[id].title:lower(), count) end
    end
    ui.text(name .. '   ' .. table.concat(parts, ', '))
  end
end

local function toggle(app, key, label)
  if Sim.has['ui.checkbox'] and ui.checkbox(label, app.settings[key] == true) then
    app.settings[key] = not app.settings[key]
  end
end

local function slider(app, key, id, lo, hi, scale, format)
  if not Sim.has['ui.slider'] then return end
  local old = app.settings[key] * scale
  local value = ui.slider(id, old, lo, hi, format)
  if type(value) == 'number' and value ~= old then app.settings[key] = value / scale end
end

local function settingsTab(app, W)
  toggle(app, 'beginner', 'Beginner HUD (one thing at a time)')
  toggle(app, 'showTips', 'Show mistake tips')
  toggle(app, 'readLap', 'Ask me to read my lap before the pit debrief')
  toggle(app, 'voice', 'Spoken corner callouts')
  toggle(app, 'calmRadio', 'Quiet radio in Auto (a turn goes quiet after a clean pass)')
  if app.helpButton and Sim.has['vec2'] then
    ui.text('Ask for help at this turn. The lap leaves the Solo results.')
    pcall(app.helpButton.control, app.helpButton, vec2(220, 0))
  end
  if Sim.has['ui.inputText'] and (app.car.speedKmh or 0) <= 5 then
    ui.text('Setup name for comparisons (optional)')
    local ok, label = pcall(ui.inputText, '##PaceCoachSetup', app.settings.setupLabel or '')
    if ok and type(label) == 'string' then
      app.settings.setupLabel = label:gsub('%c',''):sub(1,32)
    end
  end
  toggle(app, 'brakeSound', 'Sound at the brake cue')
  toggle(app, 'brakeBeep', 'Use a beep instead of the word "brake"')
  toggle(app, 'throttleSound', 'Say "throttle" when I am late back on the power')
  toggle(app, 'spotter', 'Spotter: call cars alongside ("car left", "clear")')
  toggle(app, 'liveCoach', 'Live coaching while I drive (brake harder, ease off, wait...)')
  toggle(app, 'turnCue', 'Say "turn in" at the turn-in point')
  toggle(app, 'lineCue', 'Say "move left / right" when I am off the line before a corner')
  toggle(app, 'lessons', 'Focus corner: one thing to fix at a time')
  toggle(app, 'praise', 'Tell me when a corner goes well')
  slider(app, 'voiceVolume', '##pacecoachVolume', 0, 100, 100, 'Volume: %.0f%%')
  slider(app, 'leadS', '##pacecoachLead', 0, 1, 1, 'Brake cue earlier by: %.2f s')
  slider(app, 'callLeadS', '##pacecoachCall', 2, 6, 1, 'Call corners %.1f s before braking')
  if Sim.has['ui.button'] and ui.button('Test the voice') then
    Voice.say(app.settings.brakeBeep and 'beep' or 'brake', app.settings.voiceVolume, true)
  end
  gap()
  if not (app.plateau and app.plateau.active) then
    toggle(app, 'repeatCorner', 'Corner repeat: put me back before the focus corner after each attempt')
  end
  if app.repeatButton and Sim.has['vec2'] then
    ui.text('Button to switch corner repeat on and off:')
    pcall(app.repeatButton.control, app.repeatButton, vec2(220, 0))
  end
  toggle(app, 'ghostCar', 'Lead car to follow on the track')
  if app.priorBest then
    toggle(app, 'chaseSelf', 'Chase my best from before this session   ' .. U.formatLap(app.priorBest.timeMs))
  end
  toggle(app, 'brakeBars', 'Brake bars beside the road (fill: brake soon, red: brake harder)')
  slider(app, 'barSpread', '##pacecoachBars', 40, 200, 100, 'Brake bars: %.0f%% from the middle')
  toggle(app, 'liveLine', 'Line turns red where I have to brake at my own speed')
  toggle(app, 'cones', 'Cones and my brake marker on the track')
  toggle(app, 'cornerStrip', 'Corner strip on the HUD (pedal shapes to follow)')
  toggle(app, 'sizeHint', 'Remind me that the HUD window can be dragged bigger')
  toggle(app, 'line3d', 'Driving line on the track (needs a benchmark lap)')
  toggle(app, 'ghostPedals', 'Pedal bars on the advanced HUD')
  toggle(app, 'paceBar', 'Speed bar against the benchmark')
  gap()
  toggle(app, 'gamepad', 'I use a gamepad, not a wheel')
  toggle(app, 'mph', 'Speeds in mph')
  toggle(app, 'swapLR', 'Swap left and right (only if callouts are mirrored)')
  gap()
  toggle(app, 'sessionLog', 'Keep the last laps of each session for the replay')
  gap()
  line('Updates', C.dim)
  toggle(app, 'sharedLaps', 'Download a shared fast lap for this car and track, if there is one')
  toggle(app, 'autoCheck', 'Look for a new version when the app starts')
  toggle(app, 'autoInstall', 'Download and install new versions without asking')
  local u = app.updater
  ui.text('Installed: ' .. tostring(app.version) .. '   ' .. updateStatus(app))
  if u and not Sim.has['web.get'] then
    line(S.update.noWeb, C.orange)
  elseif u and Sim.has['ui.button'] then
    if (u.state == 'idle' or u.state == 'current' or u.state == 'failed') and ui.button('Check for updates') then
      u:check()
    end
    if u.state == 'available' and ui.button('Update now') then u:install() end
    if u.state == 'done' and Sim.has['ac.unloadApp'] and ui.button('Reload No Notes now') then
      Sim.unloadApp()
    end
  end
  gap()
  if not app.settingsPersist then
    line('Settings cannot be saved on this CSP build; they reset each session.', C.orange)
  end
  paragraph('Saved laps: ' .. tostring(app.dataDir or 'not set'), W)
end

local function diagnosticsTab(app, W)
  line('No Notes ' .. tostring(app.version) .. '   state: ' .. tostring(app.state), C.white)
  if Sim.fatal then
    line('Missing essentials: ' .. Sim.fatal, C.red)
  end
  if app.lastError then
    line('Last error:', C.red)
    paragraph(app.lastError, W)
  end
  ui.text('Track: ' .. tostring(app.trackId) .. '   Car: ' .. tostring(app.carId))
  if app.track then
    ui.text(string.format('Line: %d cells, %.0f m (game says %.0f m), %d corners',
      app.track.n, app.track.lengthM, app.sim.trackLengthM or 0, #app.track.corners))
  end
  ui.text('Left/right: ' .. tostring(app.leftSource or 'not measured yet'))
  if app.grip then
    local g = app.grip
    ui.text(string.format('Grip estimate: lateral %.2f / %.2f / %.2f / %.2f g, braking %.2f g',
      g.lat[1], g.lat[2], g.lat[3], g.lat[4], g.brake))
  end
  ui.text('Voice: ' .. tostring(Voice.status) .. '   clips played: ' .. tostring(Voice.played)
    .. (Voice.missing and ('   missing clip: ' .. Voice.missing) or ''))
  ui.text('Live coach: ' .. ((app.gauge and app.gauge.active) and 'comparing with ' .. tostring(app.coachLabel)
    or 'waiting for a benchmark lap') .. '   update: ' .. updateStatus(app))
  ui.text(string.format('Other cars of this model: %d   benchmark: %s   line on track: %s',
    #app.others, tostring(app.benchLabel or 'none'), tostring(Markers.status)))
  ui.text('Brake bars: ' .. tostring(Edges.status))
  ui.text('Lap file: ' .. tostring(app.lastSave or 'nothing saved yet'))
  gap()

  line('Live values (they should change as you drive)', C.dim)
  local s = app.car
  if s.pos then
    ui.text(string.format('position %.4f   speed %.0f km/h   throttle %.2f   brake %.2f',
      s.pos, s.speedKmh or 0, s.gas or 0, s.brake or 0))
    ui.text(string.format('steer %s deg   gear %s   lap time %s   laps %s   wheels off %s',
      s.steer and string.format('%.0f', s.steer) or 'n/a', tostring(s.gear),
      U.formatLap(s.lapTimeMs), tostring(s.lapCount), tostring(s.wheelsOut)))
    ui.text(string.format('lateral g %s   slide angle %s   pit lane %s',
      s.latG and string.format('%.2f', s.latG) or 'n/a',
      s.velAngleDeg and string.format('%.0f deg', s.velAngleDeg) or 'n/a',
      tostring(s.inPitlane)))
    if s.hasSlipRatio then
      ui.text(string.format('wheel slip  FL %.2f  FR %.2f  RL %.2f  RR %.2f',
        s.slipRatio[1], s.slipRatio[2], s.slipRatio[3], s.slipRatio[4]))
    end
  else
    ui.text('No car data yet.')
  end
  gap()

  line('API self-test', C.dim)
  local missing = 0
  for _, row in ipairs(Sim.report) do
    if not row.ok then
      missing = missing + 1
      line('missing   ' .. row.name .. (row.essential and '   (essential)' or '   (optional)'),
        row.essential and C.red or C.orange)
    end
  end
  if missing == 0 then
    line(string.format('All %d checks passed.', #Sim.report), C.green)
  else
    line(string.format('%d of %d checks passed.', #Sim.report - missing, #Sim.report), C.dim)
  end
end

local function navigate(app,name,k)
  if name == 'Learn' then openLesson(app,k) else Panel.tab = name end
end

function Panel.draw(app)
  local win = ui.windowSize()
  local W = win.x
  local function openTab(name,k) navigate(app,name,k) end
  if app.returnCheck and app.returnCheck:panel(app,W,openTab) then return end
  local d = app.diagnosis
  local parked = (app.car.speedKmh or 0) <= 5
  if parked and d and d.pending and Panel.offered ~= d.pending and app.settings.readLap then
    Panel.tab, Panel.offered = 'Coach', d.pending
  end
  if Sim.has['ui.button'] and Sim.has['ui.sameLine'] then
    local function row(items, primary)
      for i,name in ipairs(items) do
        if i > 1 and not (i == 5 and W < 510) then ui.sameLine() end
        if ui.button(Panel.tab == name and ('[ ' .. name .. ' ]') or name) then
          -- Opening another panel opts out before any timing evidence can
          -- be seen. A skipped challenge never changes the accuracy score.
          if name ~= 'Coach' and d then d:skip() end
          Panel.tab, Panel.more = name, not primary
        end
      end
    end
    row(TABS, true)
    ui.sameLine()
    if ui.button(Panel.more and 'Less' or 'More') then Panel.more = not Panel.more end
    if Panel.more then row(MORE, false) end
    if Sim.has['ui.separator'] then ui.separator() end
  else
    Panel.tab = 'Diagnostics'
  end
  local tab = Panel.tab
  if app.state == 'init' or app.state == 'incompatible' then tab = 'Diagnostics' end
  if app.support and app.support.mode == 'solo' and (app.car.speedKmh or 0) > 5
      and (tab == 'Coach' or tab == 'Learn' or tab == 'Teacher' or tab == 'Track' or tab == 'Driver' or tab == 'School' or tab == 'Ask') then
    line('SOLO   /   Debrief when parked', C.green)
    if ui.button('Coaching controls') then Panel.tab = 'Progress' end
    return
  end
  if tab == 'Progress' then
    progressTab(app, W)
  elseif tab == 'Driver' then
    Portrait.draw(app,W,openTab)
    ChallengePanel.draw(app,W,openTab)
    Driver.draw(app,W)
  elseif tab == 'School' then
    School.draw(app,W)
  elseif tab == 'Ask' then
    Ask.draw(app,W,openTab)
  elseif tab == 'Coach' then
    if parked and d and (d.pending or d.result) and app.settings.readLap then
      Diagnosis.draw(app,W,openTab)
      if d.result and app.challenges then app.challenges:read(app) end
      return
    end
    if Refresher.draw(app,W,openTab) and app.plateau.active then return end
    if app.plateau and app.plateau.active then
      paragraph(app.plateau:summary(),W-24)
      return
    end
    coachTab(app, W)
  elseif tab == 'Learn' then
    learnTab(app, W)
  elseif tab == 'Track' then
    trackTab(app, W, openTab)
  elseif tab == 'Teacher' then
    teacherTab(app, W)
  elseif tab == 'Laps' then
    lapsTab(app, W)
  elseif tab == 'Mistakes' then
    mistakesTab(app, W)
  elseif tab == 'Settings' then
    settingsTab(app, W)
  else
    diagnosticsTab(app, W)
  end
end

return Panel
