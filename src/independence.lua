-- Pit display only. All timing windows and exclusions belong to the
-- support model, so the numbers here agree with the session report.
local G = require('src/gfx')
local U = require('src/util')
local Sim = require('src/sim')
local C = G.colors
local Board = {}

local names = require('src/support').names
local cues = {
  adaptive = 'Varies by turn', guided = 'Normal prompts', light = 'Directions and braking',
  route = 'Directions only', solo = 'Coaching off', memory = 'One-lap exercise',
}

local function area(W)
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return end
  local p = ui.getCursor()
  local w = W - 2 * p.x - 12
  if w >= 320 then return p.x, p.y, w end
end

local function plain(s, W)
  for _, line in ipairs(U.wrapText(s, math.max(16, math.floor((W - 28) / 7.5)))) do ui.text(line) end
end

local function wrap(s, width)
  local lines, line = {}, ''
  for word in s:gmatch('%S+') do
    local nextLine = line == '' and word or (line .. ' ' .. word)
    if line ~= '' and G.textWidth(nextLine, 14) > width then
      lines[#lines + 1], line = line, word
    else
      line = nextLine
    end
  end
  if line ~= '' then lines[#lines + 1] = line end
  return lines
end

local function seconds(ms)
  return ms and string.format('%.3f s', ms / 1000) or '--'
end

-- Compare the current solo value with each named baseline. A lower
-- median means faster, a smaller range means more repeatable.
local function change(now, baseline, spread)
  if not now or not baseline then return '--', C.faint end
  local diff = now - baseline
  if math.abs(diff) <= baseline * .001 then return 'Steady', C.cyan end
  local direction = spread and (diff < 0 and 'tighter' or 'wider') or (diff < 0 and 'faster' or 'slower')
  return seconds(math.abs(diff)) .. ' ' .. direction, diff < 0 and C.green or C.yellow
end

local function sample(ms, n)
  if ms then return U.formatLap(ms) end
  return string.format('%d / 3 laps', math.min(3, n or 0))
end

local function status(s)
  local now, nextMode = names[s.mode] or 'Guided', names[s.next]
  if nextMode and nextMode ~= now then return now .. ' now   /   ' .. nextMode .. ' at the line' end
  return now .. '   /   ' .. (cues[s.mode] or cues.guided)
end

-- A lap can have seven different cue plans while the driver's overall
-- progression is still Guided. Distinguish the actual lap from its gate.
local function current(app)
  local s, lap = app.support, app.recorder and app.recorder.lap
  if s and lap and ((lap.adaptive and lap.varied) or lap.requested) then
    local nextMode = s.next
    if s.choice == 'auto' and nextMode ~= 'solo' then nextMode = 'adaptive' end
    return setmetatable({mode='adaptive',next=nextMode},{__index=s})
  end
  return s
end

-- One quiet line on the Coach tab. The Progress tab has the comparisons.
function Board.summary(app, W)
  local s = current(app)
  if not s then return end
  local x, y, w = area(W)
  if not x then plain(status(s), W) return end
  local stats = s.stats or {}
  local label = (stats.soloMs and 'Solo median   ' or 'Solo   ') .. sample(stats.soloMs, stats.soloN)
  local space = w - G.textWidth(label, 13) - 30
  local text = status(s)
  G.text(text, G.fitSize(text, 14, space), x + 5, y + 3, C.dim)
  G.textRight(label, 13, x + w - 5, y + 3, C.cyan)
  ui.offsetCursorY(25)
end

local function modeCard(s, x, y, w)
  local lines = wrap(s.reason or '', w - 32)
  local h = 63 + #lines * 18
  G.rect(x, y, x + w, y + h, C.focusBg, 6)
  G.mark(x + 16, y + 13, 1, C.cyan)
  G.text('NOW', 11, x + 41, y + 11, C.cyan)
  G.textRight('AT THE NEXT LINE', 11, x + w - 15, y + 11, C.dim)
  local mode = names[s.mode] or 'Guided'
  G.text(mode, 21, x + 14, y + 27, C.white)
  local left = x + 23 + G.textWidth(mode, 21)
  local nextMode = names[s.next] or mode
  local right = x + w - 15
  local desc = cues[s.mode] or cues.guided
  G.text(desc, G.fitSize(desc, 13, right - G.textWidth(nextMode, 18) - left - 12), left, y + 34, C.dim)
  G.textRight(nextMode, 18, right, y + 30, nextMode == mode and C.white or C.yellow)
  for i, line in ipairs(lines) do
    G.text(line, G.fitSize(line, 14, w - 32), x + 15, y + 54 + (i - 1) * 18, C.dim)
  end
  return y + h + 5
end

local function comparisons(t)
  local n = math.max(0, (t.soloN or 0) - 3)
  return {
    { 'Previous 3 solo', sample(t.previousMs, n), change(t.soloMs, t.previousMs) },
    { 'Prior spread', seconds(t.previousSpreadMs), change(t.spreadMs, t.previousSpreadMs, true) },
    { 'Last 3 guided', sample(t.guidedMs, t.guidedN), change(t.soloMs, t.guidedMs) },
  }
end

local function cleanRate(t)
  if not t.attempts or t.attempts == 0 then return '--', 'No solo attempts' end
  local n = t.attempts
  return string.format('%d / %d', t.clean, n), n == 1 and 'Last attempt' or string.format('Last %d attempts', n)
end

local function soloCard(t, x, y, w)
  local l, r = x + 15, x + w - 15
  local width = r - l
  local mid, side = l + width * .41, l + width * .72
  local clean, attempts = cleanRate(t)
  G.rect(x, y, x + w, y + 210, C.cardBg, 6)
  G.text('LAST 3 CLEAN SOLO LAPS', 11, l, y + 12, C.cyan)
  G.textRight('CLEAN SOLO', 11, r, y + 12, C.dim)
  local pace, range = sample(t.soloMs, t.soloN), seconds(t.spreadMs)
  local size = G.fitSize(pace, t.soloMs and 28 or 21, mid - l - 14)
  G.text(pace, size, l, y + 58 - size, t.soloMs and C.white or C.dim)
  size = G.fitSize(range, 22, side - mid - 12)
  G.text(range, size, mid, y + 58 - size, t.spreadMs and C.white or C.faint)
  G.textRight(clean, 21, r, y + 37, t.attempts and t.attempts > 0 and C.white or C.faint)
  G.text(t.soloMs and 'Median' or 'For a median', 12, l, y + 64, C.dim)
  G.text('Spread', 12, mid, y + 64, C.dim)
  G.textRight(attempts, G.fitSize(attempts, 12, r - side + 6), r, y + 64, C.dim)

  G.line(l, y + 87, r, y + 87, C.barBg)
  local col = l + width * .565
  G.text('CLEAN LAPS', 11, l, y + 97, C.faint)
  G.textRight('BASELINE', 11, col, y + 97, C.faint)
  G.textRight('SOLO NOW', 11, r, y + 97, C.faint)
  for i, row in ipairs(comparisons(t)) do
    local top = y + 115 + (i - 1) * 22
    G.text(row[1], G.fitSize(row[1], 14, width * .31), l, top, C.dim)
    G.textRight(row[2], G.fitSize(row[2], 14, width * .235), col, top, C.white)
    G.textRight(row[3], G.fitSize(row[3], 14, r - col - 10), r, top, row[4])
  end
  local key = 'Spread is the gap between your fastest and slowest lap.'
  G.text(key, G.fitSize(key, 12, width), l, y + 186, C.faint)
  return y + 215
end

-- Each lap carries a letter for the cue mode and a distinct shape for
-- its quality. Never draw placeholder laps to fill an incomplete history.
local function symbol(quality, cx, cy)
  if quality == 'clean' then
    G.dot(cx, cy, 3.2, C.green)
  elseif quality == 'invalid' then
    G.line(cx-3, cy-3, cx+3, cy+3, C.orange, 2)
    G.line(cx+3, cy-3, cx-3, cy+3, C.orange, 2)
  elseif quality == 'traffic' then
    G.line(cx-3, cy-3, cx-3, cy+3, C.yellow, 2)
    G.line(cx+3, cy-3, cx+3, cy+3, C.yellow, 2)
  else
    G.line(cx-4, cy, cx+4, cy, C.faint, 2)
  end
end

local function timeline(rows, x, y, w)
  local l, r = x + 15, x + w - 15
  local width = r - l
  local n = math.min(#rows, math.floor(width / 21))
  if n == 0 then return y end
  G.rect(x, y, x + w, y + 127, C.tipBg, 6)
  G.text('LAP HISTORY', 11, l, y + 10, C.white)
  G.textRight('NEWEST ON RIGHT', 11, r, y + 10, C.dim)
  local step = math.min(30, width / n)
  for i = 1, n do
    local row = rows[#rows - n + i]
    local cx = r - (n - i + 0.5) * step
    G.rect(cx - step/2 + 1, y + 30, cx + step/2 - 1, y + 65, C.cardBg, 3)
    G.textCenter((names[row.help] or '?'):sub(1,1), 13, cx, y + 32, row.help == 'solo' and C.cyan or C.white)
    symbol(row.quality, cx, y + 56)
  end
  local key = 'G Guided   A Adaptive   L Light   R Route   S Solo   M Memory'
  G.text(key, G.fitSize(key, 12, width), l, y + 71, C.dim)
  local labels = { 'Clean', 'Invalid', 'Traffic', 'Skipped' }
  for i, q in ipairs({ 'clean', 'invalid', 'traffic', 'skip' }) do
    local tx = l + (i - 1) * width / 4
    symbol(q, tx + 4, y + 97)
    G.text(labels[i], 12, tx + 14, y + 89, C.white)
  end
  local note = 'Traffic and skipped laps are excluded from all figures.'
  G.text(note, G.fitSize(note, 12, width), l, y + 107, C.dim)
  return y + 134
end

function Board.draw(app, W)
  local s = current(app)
  if not s then plain('Waiting for lap data.', W) return end
  local t = s.stats or {}
  local x, y, w = area(W)
  if not x then
    plain(status(s), W)
    if s.reason then plain(s.reason, W) end
    plain('Last 3 clean solo laps', W)
    plain('Median ' .. sample(t.soloMs, t.soloN) .. '   Spread ' .. seconds(t.spreadMs), W)
    local ratio, attempts = cleanRate(t)
    plain('Clean solo   ' .. ratio .. '   ' .. attempts, W)
    for _, row in ipairs(comparisons(t)) do
      plain(row[1] .. '   ' .. row[2] .. '   Solo now ' .. row[3], W)
    end
    plain('Times use clean laps. Traffic and skipped laps are excluded.', W)
    return
  end
  local top = modeCard(s, x, y, w)
  top = soloCard(t, x, top, w)
  top = timeline(s.rows or {}, x, top, w)
  ui.offsetCursorY(top - y + 4)
end

return Board
