-- Small, optional logbook in Driver. The seven marks are always in the
-- same order as the list. Each completed row has the first result and date.
local G,Sim,U=require('src/gfx'),require('src/sim'),require('src/util')
local challenges=require('src/challenges').list
local Panel,C={},G.colors
local fmt=string.format

local function note(text,w,color)
  for _,s in ipairs(U.wrapText(text,math.max(18,math.floor((w-32)/8)))) do
    if color and Sim.has['ui.textColored'] then ui.textColored(s,color) else ui.text(s) end
  end
end

local function area(W)
  if Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY'] then
    local p=ui.getCursor()
    local w=W-2*p.x-12
    if w>=300 then return p.x,p.y,w end
  end
end

local function strip(c,W)
  local x,y,w=area(W)
  local k=c.order[#c.order]
  local title=fmt('CHALLENGES    %d / %d',#c.order,#challenges)
  local latest=k and 'Latest    '..challenges[k][1]
  if not x then
    note(title,W,C.white)
    if latest then note(latest,W,C.green) end
    return
  end
  local h=k and 58 or 36
  G.rect(x,y,x+w,y+h,C.tipBg,5)
  G.text(title,12,x+12,y+10,C.white)
  for i=1,#challenges do
    local r=x+w-18-(#challenges-i)*17
    local color=c.done[i] and C.green or (i==3 and c.shot) and C.yellow or C.faint
    G.line(r-4,y+22,r,y+12,color,c.done[i] and 6 or 2)
  end
  if latest then
    G.text(latest, G.fitSize(latest,14,w-117),x+12,y+29,C.green)
    G.textRight(c.done[k].date,12,x+w-12,y+31,C.dim)
  end
  ui.offsetCursorY(h+5)
end

local function item(c,i,W)
  local x,y,w=area(W)
  local r=c.done[i]
  local label=challenges[i][1]
  local body=r and r.fact or challenges[i][2]
  local stamp=r and r.date or (i==3 and c.shot) and 'Armed' or 'Open'
  local color=r and C.green or (i==3 and c.shot) and C.yellow or C.dim
  if not x then
    note(label..'    /    '..stamp,W,color)
    note(body,W,C.dim)
    return
  end
  local lines=U.wrapText(body,math.floor((w-32)/8))
  local h=32+#lines*17
  G.rect(x,y,x+w,y+h,C.cardBg,4)
  G.rect(x+3,y+8,x+6,y+h-8,color,1)
  G.text(label,G.fitSize(label,15,w-120),x+16,y+5,r and C.green or C.white)
  G.textRight(stamp,12,x+w-12,y+8,color)
  for n,s in ipairs(lines) do
    G.text(s,G.fitSize(s,13,w-30),x+16,y+25+(n-1)*17,C.dim)
  end
  ui.offsetCursorY(h+4)
end

function Panel.draw(app,W,openTab)
  local c=app.challenges
  if not c or app.playbackHelp or not app.car or (app.car.speedKmh or 0)>5 or
      (app.profile and app.profile.active) then return end
  strip(c,W)
  if not Sim.has['ui.button'] then return end
  if ui.button(c.open and 'Hide challenges' or 'Show challenges') then c.open=not c.open end
  if c.note then note(c.note,W,C.yellow) end
  if c.open then
    for i=1,#challenges do
      item(c,i,W)
      if i==3 and not c.done[i] then
        if c.shot then
          if ui.button('Cancel One Shot') then c.shot,c.note=nil,nil end
        elseif ui.button('Arm One Shot') then c:arm(app) end
      end
    end
    note('First results stay on this device. Solo turns coaching prompts off. External assists can still be active.',W,C.dim)
    if not c.path or c.readOnly or c.saved==false then
      note('New results are available for this session only.',W,C.orange)
    end
  end
  if Sim.has['ui.separator'] then ui.separator() end
end

return Panel
