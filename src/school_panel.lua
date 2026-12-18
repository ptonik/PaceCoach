-- Pit-only school. The diagrams are schematic, never a driving line.
local G, Sim, U = require('src/gfx'), require('src/sim'), require('src/util')
local School, Study = require('src/school'), require('src/study')
local RacePanel = require('src/racecraft_panel')
local Panel, C = {}, G.colors

local function line(s, color)
  if Sim.has['ui.textColored'] then ui.textColored(s, color or C.white) else ui.text(s) end
end

local function text(s, W, color)
  for _, row in ipairs(U.wrapText(s, math.max(20, math.floor((W-28)/8)))) do line(row, color) end
end

local function area(W)
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) then return end
  local p = ui.getCursor()
  local w = W - 2*p.x - 12
  if w >= 300 then return p.x, p.y, w end
end

local function nav(s, page)
  if s.active then return end
  s.page, s.feedback, s.turn = page, nil, nil
end

-- A small sweep through the syllabus. Solid dots indicate a correct
-- answer or a completed task. The current chapter has the long underline.
local function hero(W, s, c, first, n)
  local x, y, w = area(W)
  local title = string.format('%02d / %02d   %s', s.page-first+1, n, c.skill:upper())
  local result = s.passed[s.page]
  local tag = ({ practice = 'PRACTISED', solo = 'SOLO CHECK', logged = 'LOGGED' })[result]
    or (s.known[s.page] and 'ANSWERED' or '')
  if s.active then tag = string.format('%d / %d', s.active.count, c.need) end
  if not x then
    text(title, W, C.yellow)
    text(c.title .. '   ' .. tag, W)
    return
  end
  G.rect(x,y,x+w,y+92,C.cardBg,6)
  G.mark(x+15,y+13,1,C.yellow)
  G.text(title, G.fitSize(title,11,w-150), x+40,y+10,C.yellow)
  if tag ~= '' then G.textRight(tag,11,x+w-15,y+10,C.green) end
  G.text(c.title,G.fitSize(c.title,24,w-30),x+14,y+31,C.white)
  local dx = (w-25)/n
  for j = 0,n-1 do
    local k, left = first+j, x+14+dx*j
    G.rect(left,y+69,left+dx-5,y+74,s.passed[k] and C.green or C.barBg,2)
    if s.known[k] then G.dot(left+dx/2-2,y+71.5,2.4,C.cyan) end
    if k == s.page then G.rect(left,y+79,left+dx-5,y+81,C.yellow,1) end
  end
  ui.offsetCursorY(100)
end

local function apexDiagram(W, a)
  local x, y, w = area(W)
  if not x then return end
  local column = w/3
  for i, label in ipairs(School.plans) do
    local mid, cy = x+(i-.5)*column, y+65
    local hot = a and a.count+1 == i
    local color = hot and C.yellow or C.cyan
    -- A sector of a 90 degree right-hander. Vary only the angular position
    -- at which the imagined line brushes the inside edge of the road.
    local path, road = {}, {}
    local touch = ({ .30, .5, .70 })[i]
    local function point(f, radius)
      local t = f*math.pi/2
      return mid+24-radius*math.cos(t), cy-radius*math.sin(t)
    end
    for j = 0,20 do
      local f = j/20
      local blend = f < touch and f/touch or (1-f)/(1-touch)
      path[#path+1], path[#path+2] = point(f,54-14*blend*blend)
      road[#road+1], road[#road+2] = point(f,47)
    end
    G.polyline(road,21,C.barBg,20)
    G.polyline(path,21,color,2)
    local ax, ay = point(touch,40)
    G.dot(ax,ay,4,color)
    G.textCenter(label,13,mid,y+70,color)
  end
  ui.offsetCursorY(94)
end

local function selectTurn(app, W, s)
  local corners = app.track and app.track.corners or {}
  if #corners == 0 then return end
  local comeback = s.page == 11 and Study.previous(app)
  if not s.turn then
    s.turn = comeback and comeback.k or (app.support and app.support.split and app.support.split.k)
      or (app.lesson and app.lesson.focus and app.lesson.focus.k) or 1
  end
  if not corners[s.turn] then s.turn = 1 end
  if not s.active then
    if ui.button('Previous turn') then s.turn, s.feedback = U.wrapIndex(s.turn-1,#corners), nil end
    ui.sameLine()
    if ui.button('Next turn') then s.turn, s.feedback = U.wrapIndex(s.turn+1,#corners), nil end
  end
  local c = corners[s.turn]
  local name = c.name .. '   ' .. c.severity .. ' ' .. c.dir
  if s.page == 6 and corners[s.turn+1] then name = name .. ' into ' .. corners[s.turn+1].name end
  if comeback and s.turn == comeback.k then name = name .. '   Last session / ' .. comeback.title end
  text(name, W, C.cyan)
end

local function results(W, s)
  local a = s.active or s.last
  if not a or a.id ~= s.page then return end
  if a.target and s.active then
    text((a.id == 10 and 'Best to beat   ' or 'Lap target   ') .. U.formatLap(a.target), W, C.cyan)
  end
  if a.id == 3 then
    for i, r in ipairs(a.samples) do
      text(string.format('%s plan    %.3f s    Exit %.1f km/h', School.plans[i], r.ms/1000, r.v), W)
    end
    if a.count == 3 then
      text('Did the quickest split also give the fastest exit? Repeat the promising line before deciding.', W, C.cyan)
    else
      line('Next plan   ' .. School.plans[a.count+1], C.yellow)
    end
  elseif a.id == 6 and a.samples[1] then
    text(string.format('First split    %.3f s    Exit %.1f km/h',a.samples[1].ms/1000,a.samples[1].v), W, C.dim)
  elseif a.id == 11 and a.reference then
    text(string.format('Saved split    %.3f s    Exit %.1f km/h',a.reference.ms/1000,a.reference.v), W, C.dim)
  end
end

function Panel.draw(app, W)
  local s = app.school
  if not s then text('Waiting for a car and circuit.', W) return end
  if (app.car and app.car.speedKmh or 0) > 5 then
    text('School   /   Review when parked.', W, C.dim)
    return
  end
  if not Sim.has['ui.button'] or not Sim.has['ui.sameLine'] then text(s:summary(), W) return end
  if not s.active and not (app.racecraft and app.racecraft.active) then
    if ui.button(s.page > School.lessons and 'Back to lessons' or 'Challenges') then
      nav(s, s.page > School.lessons and 1 or School.lessons+1)
    end
    local lo = s.page > School.lessons and School.lessons+1 or 1
    local n = lo == 1 and School.lessons or #School.chapters-School.lessons
    ui.sameLine()
    if ui.button('Previous') then nav(s,lo+(s.page-lo-1)%n) end
    ui.sameLine()
    if ui.button('Next') then nav(s,lo+(s.page-lo+1)%n) end
  end
  local first = s.page > School.lessons and School.lessons+1 or 1
  local c = School.chapters[s.page]
  hero(W,s,c,first,first == 1 and School.lessons or #School.chapters-School.lessons)
  if s.page == 3 then apexDiagram(W, s.active) end
  if not s.active and c.ask then
    text(c.ask,W)
    if not s.known[s.page] then
      for i, option in ipairs(c.options) do
        if i > 1 then ui.sameLine() end
        if ui.button(option) then s:answer(i) end
      end
      if not s.known[s.page] then
        if s.guesses[s.page] then text('Try again. ' .. c.why,W,C.yellow) end
        return
      end
    end
    text(c.why,W,C.green)
  end
  line(c.need and 'ON TRACK' or 'SELF REVIEW', C.yellow)
  text(c.drill,W)
  if s.page==7 then RacePanel.draw(app,W) return end
  if c.turn then selectTurn(app,W,s) end
  results(W,s)
  if s.feedback then text(s.feedback,W,C.cyan) end
  if s.active then
    if ui.button('Stop exercise') then s:cancel(app) end
  elseif c.need then
    if not c.solo and ui.button('Start drill') then s:start(app,false) end
    if s.page ~= 3 and not s.active then
      if not c.solo then ui.sameLine() end
      if ui.button('Start Solo check') then s:start(app,true) end
      text('Solo requests quiet laps until this check ends. Your previous choice resumes at the following line.',W,C.dim)
    end
  end
  if s.saved == false then text('Results are available for this session only.',W,C.orange) end
end

return Panel
