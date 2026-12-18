-- Pit-only dialogue. A reply is a snapshot from when the driver asked.
-- Hold at most four turns in memory and discard them with this session.
local E = require('src/engineer')
local G = require('src/gfx')
local Sim = require('src/sim')
local U = require('src/util')
local C = G.colors
local Panel = {}

local prompts = {
  { 'Why slower here?', 'What changed on my fastest lap?' },
  { 'Spot my habits', 'Ready without the racing line?' },
  { 'Teach trail braking', 'What should I practise next?' },
}

local function reply(r, W)
  local function fallback()
    for _, block in ipairs({ r.question, r.title, r.evidence, 'NEXT RUN', r.experiment }) do
      for _, line in ipairs(U.wrapText(block, math.max(12, math.floor((W - 32) / 8)))) do ui.text(line) end
    end
  end
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return fallback() end
  local p = ui.getCursor()
  local x, y, w = p.x, p.y, W - p.x * 2 - 12
  if w < 300 then return fallback() end
  -- Wrap on the actual font metrics only when the question or width changes.
  if w ~= r.width then
    local h, lines = 12, {}
    local function add(s, size, color, pad)
      local line = ''
      local function emit()
        lines[#lines + 1] = { line, G.fitSize(line, size, w - 32), color, h }
        h = h + size + 5
      end
      for word in s:gmatch('%S+') do
        local nextLine = line == '' and word or (line .. ' ' .. word)
        if line ~= '' and G.textWidth(nextLine, size) > w - 32 then
          emit()
          line = word
        else
          line = nextLine
        end
      end
      if line ~= '' then emit() end
      h = h + pad
    end
    add(r.question, 14, C.dim, 7)
    add(r.title, 21, C.white, 3)
    add(r.evidence, 15, C.dim, 10)
    r.bar = h
    add('NEXT RUN', 11, C.green, 0)
    add(r.experiment, 15, C.white, 8)
    r.lines, r.h, r.width = lines, h, w
  end
  G.rect(x, y, x + w, y + r.h, C.cardBg, 6)
  G.rect(x + 4, y + r.bar, x + 7, y + r.h - 12, C.green, 2)
  for _, line in ipairs(r.lines) do G.text(line[1], line[2], x + 16, y + line[4], line[3]) end
  ui.offsetCursorY(r.h + 8)
end

function Panel.draw(app, W, openTab)
  if app.car and (app.car.speedKmh or 0) > 5 then
    ui.text('Ask when parked. I will keep the lap data here.')
    return
  end
  local session = app.profile and app.profile.session
  if not app.pitChat or app.pitChat.track ~= app.track or app.pitChat.session ~= session then
    app.pitChat = { track = app.track, session = session, text = '', history = {} }
  end
  local chat = app.pitChat
  local h = chat.history
  local function ask(q)
    if not q:match('%S') then return end
    local r = E.ask(app, q, h[#h])
    r.lap = app.lapNumber or 0
    h[#h+1] = r
    if #h > 4 then table.remove(h, 1) end
    chat.text = ''
  end
  if Sim.has['ui.inputText'] and not chat.inputFailed then
    ui.text('Ask about your laps, a corner or a skill.')
    local ok, text = pcall(ui.inputText, '##PaceCoachAsk', chat.text)
    if ok and type(text) == 'string' then
      chat.text = text:sub(1, 180)
      ui.sameLine()
      if ui.button('Ask coach') then ask(chat.text) end
    else
      chat.inputFailed = true
    end
  end
  local r = h[#h]
  if r then
    reply(r, W)
    if r.tab and openTab then
      if ui.button(r.tab == 'Learn' and ('Study T' .. r.k) or ('Open ' .. r.tab)) then
        if r.chapter and app.school and not app.school.active then
          app.school.page, app.school.turn, app.school.feedback = r.chapter, nil, nil
        end
        openTab(r.tab, r.k)
      end
      ui.sameLine()
    end
    if (app.lapNumber or 0) ~= r.lap then
      if ui.button('Refresh') then ask(r.question) end
      ui.sameLine()
    end
    if #h > 1 then
      if ui.button('Back') then table.remove(h) end
      ui.sameLine()
    end
    if ui.button('Clear') then chat.history, chat.text = {}, '' end
    if Sim.has['ui.separator'] then ui.separator() end
  end
  if Sim.has['ui.textColored'] then
    ui.textColored(r and ('FOLLOW UP   /   after lap ' .. r.lap) or 'PIT WALL   /   OFFLINE', C.cyan)
  end
  local corners = app.track and app.track.corners or {}
  if #corners > 1 then
    local k = r and r.k or app.lesson and app.lesson.focus and app.lesson.focus.k
      or app.fade and app.fade.worst or app.support and app.support.split and app.support.split.k or 1
    if ui.button('Ask about T' .. U.wrapIndex(k - 1, #corners)) then ask('Why slower in T' .. U.wrapIndex(k - 1, #corners) .. '?') end
    if #corners > 2 then
      ui.sameLine()
      if ui.button('Ask about T' .. U.wrapIndex(k + 1, #corners)) then ask('Why slower in T' .. U.wrapIndex(k + 1, #corners) .. '?') end
    end
  end
  for _, pair in ipairs(prompts) do
    if ui.button(pair[1]) then ask(pair[1]) end
    if W >= 410 then ui.sameLine() end
    if ui.button(pair[2]) then ask(pair[2]) end
  end
end

return Panel
