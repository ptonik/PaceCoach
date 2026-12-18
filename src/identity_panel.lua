-- Compact, local driver portrait above the full history. Use the same
-- evidence in the narrow text layout and on the large pit card.
local G, Sim, U = require('src/gfx'),require('src/sim'),require('src/util')
local Panel, C, fmt = {},G.colors,string.format

local function portrait(app,v,W)
  local cur = Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY'] and ui.getCursor()
  local width = cur and W - cur.x*2 - 12 or 0
  local span = width - 32
  local s = v.spot
  local sample = v.laps == 0 and 'FIRST DRIVE' or (v.saved > v.laps and 'LAST ' or '')
    .. fmt('%d CLEAN %s HERE',v.laps,v.laps==1 and 'LAP' or 'LAPS')
  local label = s and (s.n < 6 and 'EARLY READ' or 'REPEATED')
  if width < 320 then
    ui.text('DRIVER   /   '..sample)
    for _,text in ipairs(U.wrapText(app.identity:summary(app),math.max(18,math.floor((W-24)/8)))) do
      ui.text(text)
    end
    return
  end
  local x,y = cur.x+16,cur.y
  local right = x+span
  local h = 98 + (s and 88 or 0) + (v.milestone and 24 or 0)
    + (v.radio and 40 or 0) + (v.read and 40 or 0)
  G.rect(cur.x,y,cur.x+width,y+h,C.cardBg,7)
  G.mark(x,y+15,1,C.yellow)
  G.text('DRIVER',12,x+25,y+12,C.yellow)
  G.textRight(sample,12,right,y+12,C.dim)
  local function line(t,size,top,color)
    G.text(t,G.fitSize(t,size,span),x,top,color)
  end
  line(v.title,23,y+32,v.strength and C.green or C.white)
  line(v.proof,14,y+64,C.dim)
  local top = y+88
  if s then
    G.rect(x-6,top,right+6,top+80,C.focusBg,5)
    local c = app.track.corners[s.k]
    if c.severity and c.dir and G.severityColor[c.severity] then
      G.cornerArrow(right-32,top+9,30,c.dir,c.severity,C.yellow)
    end
    local name=(c.name or ('T'..s.k))..'    /    '..label
    G.text(name,G.fitSize(name,12,span-46),x+5,top+6,C.yellow)
    G.text(s.text,G.fitSize(s.text,16,span-46),x+5,top+25,C.white)
    local tag = 'MATCHES IN YELLOW'
    G.text(tag,10,x+5,top+54,C.dim)
    local start = x+15+G.textWidth(tag,10)
    local step = math.min(20,(right-start-5)/s.n)
    for j,value in ipairs(s.values) do
      local endX = right-5-(s.n-j)*step
      local same = value == s.side
      G.rect(endX-step+3,top+(same and 54 or 61),endX,top+67,same and C.yellow or C.dim,1)
    end
    top = top+88
  end
  if v.milestone then
    line(v.milestone,14,top,C.green)
    top = top+24
  end
  if v.radio then
    line(v.radio,14,top,C.white)
    line('Median of first and latest three clean practice laps.',12,top+18,C.dim)
    top = top+40
  end
  if v.read then
    line(v.read,14,top,C.cyan)
    line('Correct turn and signal across all cars and circuits.',12,top+18,C.dim)
  end
  ui.offsetCursorY(h+6)
end

function Panel.draw(app,W,openTab)
  local p = app.profile
  if not app.identity or not p or p.active or (app.car and (app.car.speedKmh or 0)>5) then return end
  local v = app.identity:view(app)
  portrait(app,v,W)
  if v.spot and openTab and Sim.has['ui.button'] then
    if ui.button('Review T'..v.spot.k..' in Learn') then openTab('Learn',v.spot.k) end
  end
  if v.laps > 0 then
    local text = 'Compared with the reference on each pass. Conditions and references can change.'
    for _,line in ipairs(U.wrapText(text,math.max(16,math.floor((W-32)/8)))) do
      if Sim.has['ui.textColored'] then ui.textColored(line,C.dim) else ui.text(line) end
    end
  end
  if Sim.has['ui.separator'] then ui.separator() end
end

return Panel
