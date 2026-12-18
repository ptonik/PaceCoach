-- Chapter 7. A debrief, never a live instruction or an overtaking score.
local G, Sim, U = require('src/gfx'), require('src/sim'), require('src/util')
local Panel, C = {}, G.colors

local function text(s, W, color)
  for _, row in ipairs(U.wrapText(s, math.max(20, math.floor((W-28)/8)))) do
    if Sim.has['ui.textColored'] then ui.textColored(row, color or C.white) else ui.text(row) end
  end
end

local function offset(m)
  if math.abs(m) < .5 then return 'Level' end
  return string.format('%.0f m %s', math.abs(m), m > 0 and 'ahead' or 'behind')
end

local function card(W, r)
  local p = Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY'] and ui.getCursor()
  local w = p and W - 2*p.x - 12 or 0
  local labels, gaps = { 'Entry', 'Apex', 'Exit' }, { r.entry, r.apex, r.exit }
  if w >= 300 then G.rect(p.x, p.y, p.x+w, p.y+54, C.cardBg, 6) end
  for i, label in ipairs(labels) do
    local value = offset(gaps[i])
    if w >= 300 then
      local x = p.x + (i-.5)*w/3
      G.textCenter(label:upper(), 11, x, p.y+7, C.dim)
      G.textCenter(value, G.fitSize(value, 16, w/3-10), x, p.y+23, C.white)
    else text(label .. '   ' .. value, W) end
  end
  if w >= 300 then ui.offsetCursorY(60) end
end

function Panel.draw(app, W)
  local r = app.racecraft
  if not r or not app.car or not (app.car.speedKmh and app.car.speedKmh <= 1) then return end
  text('OFFLINE   /   AI TRAFFIC', W, C.yellow)
  local result = r.last
  if result and not r.active then
    text(string.format('%s   /   AI car %d at your markers (est.)', result.name, result.index), W, C.cyan)
    card(W, result)
    local mph = app.settings and app.settings.mph
    local speed = string.format('Your exit   %.0f %s', result.speed * (mph and .621371 or 1), mph and 'mph' or 'km/h')
    if result.plan ~= 1 then speed = speed .. string.format('   /   %.1f s near level', result.overlap) end
    text(speed, W)
    text(r.plans[result.plan].review, W, C.cyan)
    text('Positions are estimates. Contact, clearance and race position are unverified.', W, C.dim)
  end
  if r.note then text(r.note, W, C.dim) end
  if r.active then
    local plan = r.plans[r.active.plan]
    text(plan.name .. '   /   ' .. plan.prompt, W, C.cyan)
    text('Recording the first matching turn on a valid lap. Return here when parked.', W, C.dim)
    if Sim.has['ui.button'] and ui.button('Stop observation') then r:reset(app) end
    return
  end
  local reason = r:blocked(app)
  if reason then text(reason, W, C.dim) return end
  if not Sim.has['car.isAIControlled'] or not Sim.has['car.look'] or Sim.carCount() < 2 then
    text('Needs an offline grid with AI, driver identification and car headings.', W, C.dim)
    return
  end
  text('Choose a situation to review if it happens naturally.', W)
  if not Sim.has['ui.button'] then return end
  for i, plan in ipairs(r.plans) do
    if i > 1 and Sim.has['ui.sameLine'] then ui.sameLine() end
    if ui.button(plan.name) then
      local cars = {}
      local count = Sim.readTraffic(cars, require('src/config').spotter.maxCars)
      for j = 1, count do
        if cars[j].ai == true then r:start(app, i) return end
      end
      r.note = 'No AI opponents detected. Try an offline race with AI.'
    end
  end
end

return Panel
