-- The driving HUD: the co-driver card, the brake countdown, and one tip at a time.
-- Everything is laid out for a 460 px wide window and scales with its width.

local G = require('src/gfx')
local S = require('src/strings')
local U = require('src/util')
local config = require('src/config')
local Support = require('src/support')

local Hud = {}
local C = G.colors

local function wrap(text, size, widthPx)
  return U.wrapText(text, math.max(12, math.floor(widthPx / (size * 0.52))))
end

local function statusCard(text, W, s)
  local size = 16 * s
  local lines = wrap(text, size, W - 28 * s)
  local h = (36 + #lines * 21) * s
  G.rect(0, 0, W, h, C.cardBg, 10 * s)
  for i = 0, 2 do
    local x = (15 + 5 * i) * s
    G.line(x, 19 * s, x + 4 * s, 9 * s, C.yellow, 3 * s)
  end
  G.text('No Notes ' .. config.version, 12 * s, 37 * s, 8 * s, C.dim)
  for i, line in ipairs(lines) do
    G.text(line, size, 14 * s, (26 + (i - 1) * 21) * s, C.white)
  end
  return h + 6 * s
end

local function distanceText(m)
  if m > 0 and m < 2.5 then return '<5 m' end
  if m >= 100 then return string.format('%d m', U.round(m / 10) * 10) end
  return string.format('%d m', U.round(m / 5) * 5)
end

local function speedText(kmh, mph)
  if mph then return string.format('%d mph', U.round(kmh * 0.621371)) end
  return string.format('%d km/h', U.round(kmh))
end
Hud.speedText = speedText

local function gearText(gear)
  return S.gears[(tonumber(gear) or 0) + 2] or tostring(gear)
end
Hud.gearText = gearText

local function cornerWords(c)
  return S.severityLower[c.severity] .. ' ' .. S.dirLower[c.dir]
end

local CUE_BG = { brake = C.brakeBg, lift = C.liftBg, throttle = C.goodBg, info = C.infoBg }

-- The manoeuvre and the distance each own a fixed column. In a linked
-- corner the cue can belong to a different bend from the next apex.
local function cornerCard(app, W, s)
  local card, spot = app.card, app.spot
  local traffic = app.inTraffic or (spot and (spot.traffic or spot.left or spot.right))
  local mode = app.cueMode or (app.support and app.support.mode) or 'guided'
  local memory, route, light = mode == 'memory', mode == 'route', mode == 'light'
  local cue = card.cue
  if memory or route or (light and cue == 'throttle') then cue = nil end
  if traffic and cue == 'throttle' then cue = nil end
  local live = app.liveCue
  -- "Too fast" is the one cue that matters more than the brake call itself.
  if live and live.id == 'tooFast' and mode == 'guided' and app.clock < live.untilT and not app.lost then cue, traffic = nil, false end
  if mode ~= 'guided' or cue or traffic or app.lost or not (live and app.clock < live.untilT) then live = nil end
  local c = (live and live.corner) or (cue and card.cueCorner) or card.corner
  local tone = cue or (live and live.def.tone)
  local ink = tone and tone ~= 'brake' and C.ink or C.white
  local accent = G.severityColor[c.severity] or C.white
  local h, right, x = 112 * s, W - 16 * s, 106 * s
  G.rect(0, 0, W, h, CUE_BG[tone] or C.cardBg, 7 * s)
  G.rect(8 * s, 8 * s, 92 * s, h - 8 * s, tone and C.ink or accent, 4 * s)
  local tileInk = tone and C.white or C.ink
  G.cornerArrow(18 * s, 13 * s, 64 * s, c.dir, c.severity, tileInk)
  local tile = c.tag or c.name
  G.textCenter(tile, G.fitSize(tile, 16 * s, 74 * s), 50 * s, 79 * s, tileInk)

  local tag = S.severity[c.severity] .. ' ' .. S.dir[c.dir]
  local side
  if spot and (spot.left or spot.right) then
    side = (spot.left and spot.right and S.spot.threeWide or spot.left and S.spot.carLeft or S.spot.carRight).text
    if spot.left then G.rect(0, 0, 7 * s, h, C.red) end
    if spot.right then G.rect(W - 7 * s, 0, W, h, C.red) end
  end
  if tone then
    -- No competing diagnosis or secondary countdown while acting.
    local context = c.nickname and not side and (tag .. '   /   ' .. c.nickname) or tag
    G.text(context, G.fitSize(context, 15 * s, right-x), x, 9 * s, ink)
    if side then G.textRight(side, 15 * s, right, 9 * s, ink) end
    local action = live and live.def.text or S.cue[cue]
    local size = G.fitSize(action, 46 * s, right - x - 5 * s)
    G.text(action, size, x, 27 * s + (46 * s - size) / 2, ink)
    local hint = live and live.def.hint
    if hint and hint ~= '' then
      hint = string.format(hint, S.who[app.coachLabel] or 'the benchmark')
      G.text(hint, G.fitSize(hint, 14 * s, right - x), x, 83 * s, ink)
    elseif mode == 'guided' and card.target and card.target.minKmh and c == card.corner and cue ~= 'throttle' then
      G.text(gearText(card.target.gear) .. ' gear, ' .. speedText(card.target.minKmh, app.settings.mph),
        16 * s, x, 81 * s, ink)
    end
    return h + 4 * s, true
  end

  local source = app.coachLabel or 'estimate'
  local label = (S.benchmark[source] or source):upper()
  if app.roughLap and not app.best and not app.benchmark then label = S.hud.practice end
  if memory then label = 'MEMORY LAP'
  elseif route then label = 'ROUTE'
  elseif light then label = 'LIGHT' end
  G.mark(x + 2 * s, 13 * s, s, accent)
  if c.nickname and not side then
    local text = mode == 'guided' and c.nickname or (label .. '   /   ' .. c.nickname)
    G.text(text, G.fitSize(text, 15*s, right-x-26*s), x+26*s, 8*s, C.yellow)
  else
    G.text(label, 12 * s, x + 26 * s, 10 * s, C.dim)
  end
  if side then G.textRight(side, 14 * s, right, 8 * s, C.red) end
  local dist = card.phase == 'exit' and S.status.exit or card.inCorner and S.status.now or distanceText(card.distStartM)
  local dsize = G.fitSize(dist, 29 * s, 102 * s)
  local size = G.fitSize(tag, 29 * s, right - x - 113 * s)
  G.text(tag, size, x, 26 * s + (29 * s - size) / 2, C.white)
  G.textRight(dist, dsize, right, 26 * s + (29 * s - dsize) / 2, C.white)

  if memory or route then
    local nextMode = app.support.next
    local note = route and 'Directions only' or 'Memory lap'
    if memory and app.recall then note = 'Route only   /   ' .. app.recall.name .. ' exit check' end
    if route and app.support.mode == mode and nextMode ~= mode then note = Support.names[nextMode] .. ' at the next timing line' end
    G.text(note, G.fitSize(note,15*s,right-x), x, 70 * s, C.dim)
    return h + 4 * s, true
  end
  local tg, target = card.target
  if light then
    target = 'Directions and braking'
  elseif tg and tg.minKmh then
    target = gearText(tg.gear) .. ' gear, ' .. speedText(tg.minKmh, app.settings.mph)
  elseif not app.settings.beginner and card.estKmh and card.estKmh > 0 then
    target = '~' .. speedText(card.estKmh, app.settings.mph) .. ' ' .. S.status.estimate
  end
  local nextTurn = card.nextCorner
  local follow
  if not light and nextTurn and (not app.fade or app.fade:mode(app.recorder.lap,nextTurn.index) ~= 'solo') and (card.phase == 'exit' or (card.nextGapM or math.huge) <= 250) then
    follow = S.status.thenWord .. ' ' .. (nextTurn.tag or nextTurn.name) .. ' ' .. cornerWords(nextTurn)
    if card.phase == 'exit' then follow = follow .. ' in ' .. distanceText(card.nextGapM or 0) end
  end
  local tx = x
  if target then
    G.text(target, 16 * s, x, 61 * s, C.white)
    tx = x + G.textWidth(target, 16 * s) + 16 * s
  end
  if follow then
    local fit = G.fitSize(follow, 15 * s, right - tx)
    if fit >= 12 * s then G.text(follow, fit, tx, 62 * s, C.dim) end
  end

  -- A ten-block countdown to the next action. Clear it once the driver
  -- is already doing it, even when the predicted point slides forwards.
  local already = (app.car.brake or 0) >= config.pilot.brakingOn
    or (card.approach == 'lift' and (app.car.gas or 1) < config.pilot.liftedGas)
  if not already and card.distBrakeM and card.distBrakeM > 0 and card.phase ~= 'exit' then
    local frac = 1 - U.clamp(card.distBrakeM / config.pilot.brakeBarM, 0, 1)
    local lift = card.approach == 'lift'
    local color = lift and C.yellow or frac > 0.75 and C.red or frac > 0.4 and C.orange or C.yellow
    local text = (lift and S.hud.liftIn or S.hud.brakeIn) .. distanceText(card.distBrakeM)
    G.textRight(text, G.fitSize(text, 15 * s, 128 * s), right, 85 * s, color)
    local step = (right - x - 132 * s) / 10
    for i = 0, 9 do
      local a, b = x + step * i, x + step * (i + 1) - 3 * s
      local fill = U.clamp(frac * 10 - i, 0, 1)
      G.rect(a, 91 * s, b, 99 * s, C.barBg, s)
      if fill > 0 then G.rect(a, 91 * s, a + (b - a) * fill, 99 * s, color, s) end
    end
  end
  return h + 4 * s, traffic
end

-- The corner ahead as a strip, from a little before the brake point to the
-- exit: the benchmark's braking (red) and throttle (green) as shapes to
-- follow, your own pedals drawn over them as you go, marks for Brake, Turn
-- in, Apex and eXit, and a white line where the car is now.
local function cornerStrip(app, W, s, y)
  local plan, k = app.coachPlan, app.segIdx
  if not (app.settings.cornerStrip and plan and k and app.track) then return y end
  if app.fade and app.fade:mode(app.recorder.lap, k) ~= 'guided' then return y end
  local sl, tg, seg = plan.exitSlices[k], plan.exitTargets[k], app.segs[k]
  if not (sl and tg and seg) then return y end
  local track = app.track
  local n = track.n
  local cell = (math.floor((app.car.pos or 0) * n) % n) + 1
  local jCar = U.forward(seg.from, cell, n) + 1
  local j0 = math.max(1, (tg.brakeStartJ or tg.sJ) - math.floor(120 / track.cellM))
  local j1 = sl.count
  if jCar < j0 or jCar > j1 or j1 - j0 < 8 then return y end
  local span = sl.dist[j1] - sl.dist[j0]
  if span <= 0 then return y end

  local h = 74 * s
  G.rect(0, y, W, y + h, C.cardBg, 8 * s)
  local left, right = 56 * s, W - 16 * s
  local function X(j) return left + (right - left) * (sl.dist[j] - sl.dist[j0]) / span end
  local laneH = 17 * s
  local brakeTop, gasTop = y + 26 * s, y + 26 * s + laneH + 5 * s
  G.text(S.hud.brake, 11 * s, 10 * s, brakeTop + 2 * s, C.red)
  G.text(S.hud.gas, 11 * s, 10 * s, gasTop + 2 * s, C.green)
  G.rect(left, brakeTop, right, brakeTop + laneH, C.barBg, 2 * s)
  G.rect(left, gasTop, right, gasTop + laneH, C.barBg, 2 * s)

  -- The benchmark's shapes.
  local step = math.max(1, math.ceil((j1 - j0) / 64))
  for j = j0, j1 - 1, step do
    local x0, x1 = X(j), X(math.min(j1, j + step))
    local b, g = sl.brake[j] or 0, sl.gas[j] or 0
    if b > 0.03 then G.rect(x0, brakeTop + laneH * (1 - b), x1, brakeTop + laneH, C.pedalDimRed, 0) end
    if g > 0.03 then G.rect(x0, gasTop + laneH * (1 - g), x1, gasTop + laneH, C.pedalDimGreen, 0) end
  end

  -- Your own pedals so far: a bright bar at the level of your foot.
  local lap = app.recorder and app.recorder.lap
  if lap then
    local thick = 1.5 * s
    for j = j0, math.min(jCar, j1) - 1, step do
      local c0 = sl.cell[j]
      local b, g = lap.brake[c0], lap.gas[c0]
      if b then
        local x0, x1 = X(j), X(math.min(j1, j + step))
        local yb = brakeTop + laneH * (1 - U.clamp(b, 0, 1))
        local yg = gasTop + laneH * (1 - U.clamp(g or 0, 0, 1))
        G.rect(x0, math.max(brakeTop, yb - thick), x1, math.min(brakeTop + laneH, yb + thick), C.white, 0)
        G.rect(x0, math.max(gasTop, yg - thick), x1, math.min(gasTop + laneH, yg + thick), C.white, 0)
      end
    end
  end

  -- Marks, and where the car is.
  local lastMark = -math.huge
  local function mark(j, letter)
    if not j or j < j0 or j > j1 then return end
    local x = X(j)
    if x < lastMark + 14 * s then return end
    lastMark = x
    G.rect(x - 0.5 * s, y + 21 * s, x + 0.5 * s, gasTop + laneH, C.faint, 0)
    G.textCenter(letter, 11 * s, x, y + 5 * s, C.dim)
  end
  -- The number that matters most: the slowest speed, before and after.
  local note
  if plan.estimated then
    note = 'about ' .. speedText(tg.minKmh, app.settings.mph) .. ' (' .. S.status.estimate .. ')'
  elseif jCar <= tg.minJ then
    note = 'target ' .. speedText(tg.minKmh, app.settings.mph)
  elseif lap and lap.v[tg.minCell] then
    local diff = lap.v[tg.minCell] - tg.minKmh
    note = string.format('apex %+d %s', U.round(app.settings.mph and diff * 0.621371 or diff), app.settings.mph and 'mph' or 'km/h')
  end
  if note then
    G.text(note, 12 * s, 10 * s, y + 4 * s, C.white)
    lastMark = 10 * s + G.textWidth(note, 12 * s)
  end
  local info = app.live and app.live.info[k]
  mark(tg.brakeStartJ, 'B')
  mark(info and info.turnCell and (U.forward(seg.from, info.turnCell, n) + 1) or tg.sJ, 'T')
  mark(tg.minJ, 'A')
  mark(tg.eJ, 'X')
  local xCar = X(math.min(jCar, j1))
  G.rect(xCar - s, y + 20 * s, xCar + s, gasTop + laneH + 2 * s, C.white, 0)
  return y + h + 6 * s
end

-- The instruction for the corner being worked on, shown while it is the
-- next corner.
local function focusRow(app, W, s, y)
  local lap = app.recorder and app.recorder.lap
  local f = app.settings.lessons and app.judged and app.lesson and ((lap and lap.plateauFocus) or app.lesson.focus)
  local card = app.card
  if not (f and card and card.ready and card.phase ~= 'exit' and card.corner.index == f.k) then return y end
  if (f.id == 'brakeEarly' or f.id == 'brakeLate') and
      (card.inCorner or (app.car.brake or 0) >= config.pilot.brakingOn) then return y end
  local text = app.focusText(f)
  if not text then return y end
  local h = 36 * s
  G.rect(0, y, W, y + h, C.focusBg, 8 * s)
  local label = S.lesson.focus
  if app.drill and app.drill.k == f.k and app.drill.phase == 'run' then
    label = app.drill.attempts == 1 and string.format(S.drill.start, card.corner.name)
      or string.format(S.drill.try, app.drill.attempts)
  end
  G.text(label, 13 * s, 14 * s, y + 10 * s, C.cyan)
  local tx = 14 * s + G.textWidth(label, 13 * s) + 12 * s
  local needed = not f.push and not f.steady and not f.resume and config.lesson.masterStreak or 0
  local size = G.fitSize(text, 16 * s, W - (14 + 14 * needed) * s - tx)
  G.text(text, size, tx, y + 8 * s + (16 * s - size) * 0.5, C.white)
  -- A planned cue is not a displayed cue. Clipped rows stay out of exposure counts.
  if y+h <= ui.windowSize().y then
    if lap and lap.plateauFocus then
      lap.coached = lap.coached or {}
      lap.coached[f.k] = true
    end
    if app.onInstruction then app.onInstruction('hud', f.k, text) end
  end
  for i = 1, needed do
    local cx = W - (16 + (needed - i) * 13) * s
    G.dot(cx, y + 18 * s, 4 * s, i <= f.streak and C.green or C.faint)
    if i > f.streak then G.dot(cx, y + 18 * s, 2.5 * s, C.ink) end
  end
  return y + h + 6 * s
end

-- Speed against the benchmark at this very point of the track: the bar
-- grows towards the faster side. More speed is not always a better line.
local PACE_FULL_KMH = 30
local function paceRow(app, W, s, y)
  local g = app.gauge
  if not (g and g.active and g.dv and app.settings.paceBar) then return y end
  if (app.car.speedKmh or 0) < 30 then return y end
  local h = 24 * s
  G.rect(0, y, W, y + h, C.cardBg, 8 * s)
  G.text('vs ' .. (S.benchmark[app.coachLabel] or 'benchmark'), 12 * s, 14 * s, y + 5 * s, C.dim)
  local x0, x1 = 112 * s, W - 98 * s
  local mid = (x0 + x1) / 2
  local top, bottom = y + 9 * s, y + 15 * s
  G.rect(x0, top, x1, bottom, C.barBg, 3 * s)
  local frac = U.clamp(g.dv / PACE_FULL_KMH, -1, 1)
  local color = C.dim
  if frac > 0.07 then
    color = C.cyan
    G.rect(mid, top, mid + (x1 - mid) * frac, bottom, color, 3 * s)
  elseif frac < -0.07 then
    color = C.cyan
    G.rect(mid + (mid - x0) * frac, top, mid, bottom, color, 3 * s)
  end
  G.rect(mid - s, y + 5 * s, mid + s, y + 19 * s, C.white, 0)
  local diff = app.settings.mph and (g.dv * 0.621371) or g.dv
  G.textRight(string.format('%+d %s', U.round(diff), app.settings.mph and 'mph' or 'km/h'),
    14 * s, W - 14 * s, y + 4 * s, color)
  return y + h + 6 * s
end

-- One dim line saying what the coach is working from and how to get more.
local function sourceRow(app, W, s, y)
  local text
  if app.coachLabel == 'estimate' then
    text = S.status.estimateRow
  elseif app.roughLap and not app.best and not app.benchmark then
    text = S.status.roughRow
  elseif (app.coachLabel == 'limit' or app.coachLabel == 'own') and not app.benchmark and (app.lapNumber or 0) <= 3 then
    text = S.status.soloRow
  end
  if not text then return y end
  local h = 22 * s
  G.rect(0, y, W, y + h, C.cardBg, 6 * s)
  G.text(text, G.fitSize(text, 12 * s, W - 24 * s), 12 * s, y + 4 * s, C.dim)
  return y + h + 6 * s
end

local function deltaRow(app, W, s, y)
  local best, bench = app.best, app.benchmark
  if not best and not bench then return y end
  local h = 30 * s
  G.rect(0, y, W, y + h, C.cardBg, 8 * s)
  local x = 14 * s
  local function split(ms, label)
    local text = U.formatDelta(ms)
    local color = math.abs(ms) < 5 and C.white or ms < 0 and C.green or C.red
    local size = G.fitSize(text, 20 * s, 66 * s)
    G.text(text, size, x, y + 3 * s + (20 * s - size) / 2, color)
    G.text(label, G.fitSize(label, 12 * s, 78 * s), x + 72 * s, y + 9 * s, C.dim)
    x = x + 155 * s
  end
  if app.deltaMs then split(app.deltaMs, 'to your best') end
  local name = S.benchmark[app.benchLabel] or 'benchmark'
  if app.benchDeltaMs then split(app.benchDeltaMs, 'to ' .. name) end
  local time = (best and 'best' or name) .. ' ' .. U.formatLap((best or bench).timeMs)
  G.textRight(time, G.fitSize(time, 14 * s, W - x - 14 * s), W - 14 * s, y + 7 * s, C.dim)
  return y + h + 6 * s
end

-- Your pedals above the benchmark's at the same place on the track.
local function pedalRow(app, W, s, y)
  if not app.ghost then return y end
  local h = 40 * s
  G.rect(0, y, W, y + h, C.cardBg, 8 * s)
  local labelW = 64 * s
  local x0 = 14 * s + labelW
  local half = (W - 14 * s - x0 - 10 * s) / 2
  local function bars(rowY, brake, gas, bright)
    local alphaBrake = bright and C.red or C.pedalDimRed
    local alphaGas = bright and C.green or C.pedalDimGreen
    G.rect(x0, rowY, x0 + half, rowY + 9 * s, C.barBg, 3 * s)
    G.rect(x0 + half + 10 * s, rowY, x0 + 2 * half + 10 * s, rowY + 9 * s, C.barBg, 3 * s)
    brake, gas = U.clamp(brake or 0, 0, 1), U.clamp(gas or 0, 0, 1)
    if brake > 0.02 then G.rect(x0, rowY, x0 + half * brake, rowY + 9 * s, alphaBrake, 3 * s) end
    if gas > 0.02 then
      G.rect(x0 + half + 10 * s, rowY, x0 + half + 10 * s + half * gas, rowY + 9 * s, alphaGas, 3 * s)
    end
  end
  G.text('you', 12 * s, 14 * s, y + 4 * s, C.white)
  bars(y + 7 * s, app.car.brake, app.car.gas, true)
  local name = S.benchmark[app.benchLabel] or 'benchmark'
  G.text(name, G.fitSize(name, 12 * s, labelW - 5 * s), 14 * s, y + 20 * s, C.dim)
  bars(y + 23 * s, app.ghostBrake, app.ghostGas, false)
  return y + h + 6 * s
end

local function tipCard(app, W, s, y)
  local tip = app.tip
  if not tip or app.clock >= tip.untilT then return y end
  local size = 15 * s
  if tip.wrapW ~= W then
    tip.lines = tip.body and wrap(tip.body, size, W - 28 * s) or {}
    tip.wrapW = W
  end
  local h = (34 + #tip.lines * 19) * s
  G.rect(0, y, W, y + h, C.tipBg, 5 * s)
  local accent = tip.good and C.green or C.yellow
  G.rect(0, y + 6 * s, 4 * s, y + h - 6 * s, accent, 2 * s)
  local title = tip.title
  if tip.where then title = tip.where .. '  ' .. title end
  G.text(title, G.fitSize(title, 18 * s, W - 30 * s), 14 * s, y + 6 * s, accent)
  for i, line in ipairs(tip.lines) do
    G.text(line, G.fitSize(line, size, W - 28 * s), 14 * s, y + (32 + (i - 1) * 19) * s, C.white)
  end
  return y + h + 6 * s
end

-- No map, arrows, racing line, deltas or instructional text on Solo laps.
-- Leave room for the spotter even if the driver has voice switched off.
local function soloCard(app, W, s)
  local spot = app.spot
  local side = spot and (spot.left or spot.right)
  local label = app.settings.spotter and 'Spotter only' or 'Coach off'
  if app.support.mode ~= 'solo' then
    label = 'Quiet corner'
  elseif app.support.next ~= 'solo' then label = Support.names[app.support.next] .. ' at the next line' end
  if side then
    label = (spot.left and spot.right and S.spot.threeWide or spot.left and S.spot.carLeft or S.spot.carRight).text
  end
  G.rect(0, 0, W, 42 * s, side and C.brakeBg or C.cardBg, 6 * s)
  G.mark(16 * s, 16 * s, s, side and C.white or C.green)
  G.text(app.support.mode == 'solo' and 'SOLO' or 'QUIET', 16 * s, 43 * s, 10 * s, C.white)
  G.textRight(label, (side and 21 or 15) * s, W - 15 * s, (side and 7 or 11) * s, side and C.white or C.dim)
  if app.lastError then G.text(S.status.error, 13 * s, 10 * s, 46 * s, C.red) end
end

function Hud.draw(app)
  local win = ui.windowSize()
  local W = win.x
  if W < 60 then return end
  local s = W / 460
  local y, urgent

  local support = app.support
  local mode = app.cueMode or support and support.mode or 'guided'
  if app.state == 'ready' and mode == 'solo' then return soloCard(app, W, s) end
  if app.state == 'incompatible' then
    y = statusCard(S.status.incompatible, W, s)
  elseif app.state == 'init' or app.state == 'sampling' then
    local pct = app.sampleProgress and string.format(' %d%%', U.round(app.sampleProgress * 100)) or ''
    y = statusCard(S.status.loading .. pct, W, s)
  elseif app.state == 'noline' then
    y = statusCard(S.status.noLine, W, s)
  elseif not app.track or #app.track.corners == 0 then
    y = statusCard(S.status.noCorners, W, s)
  elseif app.card and app.card.ready then
    y, urgent = cornerCard(app, W, s)
  else
    y = statusCard(S.status.loading, W, s)
  end

  if support and mode ~= 'guided' then
    if support.mode == mode and mode == 'light' and support.next ~= support.mode and not urgent then
      G.text(Support.names[support.next] .. ' at the next line', 14 * s, 12 * s, y, C.yellow)
    end
    if app.lastError then G.text(S.status.error, 13 * s, 10 * s, y + 20 * s, C.red) end
    return
  end
  local ready = app.card and app.card.ready and app.state == 'ready'
  local simple = app.settings.beginner
  local tip = app.settings.showTips and app.tip and app.clock < app.tip.untilT
  local focus, before = false, y
  if ready and not urgent and support and support.next ~= support.mode and not app.settings.repeatCorner
      and (app.car.lapTimeMs or 0) < 6500 then
    G.rect(0, y, W, y + 34 * s, C.focusBg, 6 * s)
    G.text(Support.names[support.next] .. ' at the next timing line', 16 * s, 14 * s, y + 6 * s, C.cyan)
    y = y + 38 * s
    focus = true
  elseif ready and not urgent then
    y = focusRow(app, W, s, y)
    focus = y > before
  end
  -- First priority is the driving cue, then this turn's task, then a
  -- result. On the beginner HUD they never fight for the same glance.
  local feedback = tip and not urgent and not focus
  if feedback then y = tipCard(app, W, s, y) end
  if ready and (not simple or not (feedback or focus)) then
    if not (app.inTraffic or (app.spot and app.spot.traffic)) then y = cornerStrip(app, W, s, y) end
    if not urgent then
      if not (feedback or focus) and y == before and app.roughLap and not app.best and not app.benchmark then
        y = sourceRow(app, W, s, y)
      else
        y = paceRow(app, W, s, y)
        if not (feedback or focus) and y == before then y = sourceRow(app, W, s, y) end
      end
    end
  end
  -- Keep the resize nudge away from manoeuvres and post-corner feedback.
  if ready and not (urgent or focus or feedback) and W < 600 and app.clock < 45
      and app.settings.sizeHint ~= false and y <= 150 * s then
    local h = 22 * s
    G.rect(0, y, W, y + h, C.focusBg, 5 * s)
    G.text(S.status.sizeHint, G.fitSize(S.status.sizeHint, 12 * s, W - 24 * s), 12 * s, y + 4 * s, C.dim)
    y = y + h + 6 * s
  end
  if not simple then
    y = deltaRow(app, W, s, y)
    if app.settings.ghostPedals then y = pedalRow(app, W, s, y) end
  end
  if app.lastError then
    G.rect(0, y, W, y + 24 * s, C.brakeBg, 6 * s)
    G.text(S.status.error, 13 * s, 10 * s, y + 4 * s, C.white)
  end
end

return Hud
