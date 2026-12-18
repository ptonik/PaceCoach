-- Two decisions, then one reveal. Keep times, order by loss, signal
-- descriptions and correctness off screen until both answers are locked.
local G, Sim, U = require('src/gfx'), require('src/sim'), require('src/util')
local C, Panel = G.colors, {}
local fmt = string.format

local function line(s, color)
  if Sim.has['ui.textColored'] then ui.textColored(s, color or C.white) else ui.text(s) end
end

local function copy(s, w, color)
  for _, row in ipairs(U.wrapText(s, math.max(18, math.floor((w - 32) / 8)))) do line(row, color or C.dim) end
end

local function area(W)
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return end
  local p = ui.getCursor()
  local w = W - 2 * p.x - 12
  if w >= 300 then return p.x, p.y, w end
end

local function heading(q, W, done)
  local tag = fmt('READ YOUR LAP     /     %02d     /     %s', q.number, string.upper(q.mode))
  local step = done and 'REVEAL' or q.turn and '02 / 02' or '01 / 02'
  local title = q.turn and 'What happened there?' or 'Where did you lose the most?'
  if done then
    title = q.turnHit and q.signalHit and 'You felt both.'
      or q.turnHit and 'You found the turn.'
      or q.signalHit and 'You read the signal.'
      or 'What the trace shows'
  end
  local x, y, w = area(W)
  if not x then line(tag .. '   ' .. step, C.cyan) line(title) return end
  local l, r = x + 14, x + w - 14
  G.rect(x, y, x + w, y + 77, C.focusBg, 6)
  G.mark(l, y + 15, 1, C.cyan)
  G.text(tag, G.fitSize(tag, 11, w - 125), l + 26, y + 13, C.cyan)
  G.textRight(step, 11, r, y + 13, C.dim)
  G.text(title, G.fitSize(title, 22, w - 28), l, y + 32, C.white)
  local mid = (l + r) / 2
  G.rect(l, y + 69, mid - 2, y + 71, C.cyan)
  G.rect(mid + 2, y + 69, r, y + 71, q.turn and C.cyan or C.barBg)
  ui.offsetCursorY(85)
end

local function comparison(q, W)
  local x, y, w = area(W)
  if not x then
    for _, r in ipairs(q.rows) do line(fmt('T%d    %+.3f s', r.k, r.loss / 1000), r.k == q.k and C.yellow or C.dim) end
    return
  end
  -- Signed segments share a baseline. No more than three bars.
  local positive, negative = q.loss, 0
  for _, r in ipairs(q.rows) do negative = math.max(negative, -r.loss) end
  local scale = (w - 147) / (positive + negative)
  local zero = x + 50 + negative * scale
  local height = #q.rows * 28 + 16
  G.rect(x, y, x + w, y + height, C.cardBg, 5)
  G.rect(zero - 1, y + 8, zero, y + height - 8, C.dim)
  for i, r in ipairs(q.rows) do
    local color = r.k == q.k and C.yellow or r.loss < 0 and C.green or C.dim
    local t = y + 9 + (i - 1) * 28
    local right = zero + r.loss * scale
    G.text('T' .. r.k, 14, x + 12, t, color)
    if math.abs(right - zero) >= 1 then G.rect(math.min(zero, right), t + 5, math.max(zero, right), t + 13, color, 2) end
    G.textRight(fmt('%+.3f s', r.loss / 1000), 13, x + w - 12, t, color)
  end
  ui.offsetCursorY(height + 8)
end

local function turns(q, app, d, W)
  copy('Which of these segments cost the most time against ' .. q.reference .. '?', W)
  local x, y, w = area(W)
  if x then
    local cell = w / #q.rows
    for i, r in ipairs(q.rows) do
      local c = app.track.corners[r.k]
      local l = x + (i - 1) * cell
      G.rect(l, y, l + cell - 4, y + 60, C.cardBg, 5)
      G.cornerArrow(l + 11, y + 10, 36, c.dir, c.severity, C.white)
      G.text('T' .. r.k, 15, l + 54, y + 10, C.cyan)
      G.text(c.dir or '', 12, l + 54, y + 30, C.dim)
    end
    ui.offsetCursorY(68)
  end
  for _,r in ipairs(q.rows) do
    local c=app.track.corners[r.k]
    if c.nickname then copy(c.name,W,C.white) end
  end
  for i, r in ipairs(q.rows) do
    if i > 1 and Sim.has['ui.sameLine'] then ui.sameLine() end
    if ui.button('T' .. r.k) then d:pickTurn(r.k) return end
  end
  if Sim.has['ui.sameLine'] then ui.sameLine() end
  if ui.button('Not sure') then d:pickTurn('?') return end
  copy('Make two calls from memory. You will see both answers together.', W)
end

local function reveal(q, d, W, openTab, app)
  local chosen = q.turn == '?' and 'Not sure' or 'T' .. q.turn
  copy('Your call    /    ' .. chosen .. '    /    ' .. q.choice, W, C.white)
  copy('Largest gap against ' .. q.reference .. ' across the turns shown', W)
  comparison(q, W)
  copy((app.track.corners[q.k].name or ('T' .. q.k)) .. '    ' .. q.proof, W, C.white)
  if q.chain then copy(q.chain, W) end
  copy('The trace shows what changed. A single pass cannot tell us why.', W)
  line('TRY NEXT', C.green)
  copy(q.experiment, W, C.white)
  copy(d:summary(), W)
  if not d.path or d.saved == false or d.readOnly then copy('New reads are available for this session only.', W, C.orange) end
  if openTab and ui.button('Study T' .. q.k) then d:skip() openTab('Learn', q.k) return end
  if openTab and Sim.has['ui.sameLine'] then ui.sameLine() end
  if ui.button('Continue to debrief') then d:skip() end
end

function Panel.draw(app, W, openTab)
  if not app.car or (app.car.speedKmh or 0) > 5 then ui.text('Read your lap when parked.') return end
  local d = app.diagnosis
  local q = d and (d.pending or d.result)
  if not q then return end
  if not Sim.has['ui.button'] then ui.text(d:summary()) return end
  heading(q, W, d.result)
  if d.result then reveal(q, d, W, openTab, app) return end
  if not q.turn then turns(q, app, d, W)
  else
    copy('At the turn with the biggest loss, which statement fits your trace? Compare with ' .. q.reference .. '.', W)
    for _, opt in ipairs(q.options) do
      if ui.button(opt.label) then d:pickSignal(opt.id) return end
    end
    if ui.button('Not sure') then d:pickSignal('?') return end
  end
  copy('Not sure counts as an attempt. Skip leaves your record alone.', W)
  if ui.button('Skip to debrief') then d:skip() end
end

return Panel
