-- Pit-only invitation. Labels and lap markers survive the text-only CSP
-- fallback. The chip row shows completed attempts, never predicted ones.
local G,Sim,U=require('src/gfx'),require('src/sim'),require('src/util')
local Panel,C,fmt={},G.colors,string.format

local function text(s,W,color)
  for _,l in ipairs(U.wrapText(s,math.max(18,math.floor((W-32)/8)))) do
    if color and Sim.has['ui.textColored'] then ui.textColored(l,color) else ui.text(l) end
  end
end

local function strip(W,warmup,done)
  local n=warmup+5
  if W<360 or not Sim.has['ui.getCursor'] or not Sim.has['ui.offsetCursorY'] then
    text((warmup>0 and '3 Solo   /   ' or '')..'2 practice   /   3 Solo',W,C.cyan)
    return
  end
  local p=ui.getCursor()
  local step=(W-2*p.x-10)/n
  for i=1,n do
    local x,y=p.x+(i-1)*step,p.y+5
    local quiet=i<=warmup or i>warmup+2
    local color=i<=done and C.green or quiet and C.cyan or C.yellow
    G.rect(x,y,x+step-4,y+29,C.cardBg,4)
    G.rect(x,y+26,x+step-4,y+29,color,1)
    G.textCenter(quiet and 'Solo' or 'Cue',12,x+step*.5-2,y+5,color)
  end
  ui.offsetCursorY(42)
end

function Panel.draw(app,W,openTab)
  local p=app.plateau
  if not p or (app.car.speedKmh or 0)>5 or not p:summary() then return false end
  if p.active then
    local a=p.active
    text('ONE TURN   /   IN PROGRESS',W,C.cyan)
    text(p:summary(),W,C.white)
    strip(W,a.warmup,a.finished)
    text('Keep each approach similar. Extra help, traffic or a cut ends this check.',W,C.dim)
    if Sim.has['ui.button'] and ui.button('Stop refresher') then p:cancel(app) end
  elseif p.offer then
    local o=p.offer
    text('TEN CLEAN LAPS   /   STEADY PACE',W,C.cyan)
    text((app.track.corners[o.k].name or ('T'..o.k))..'    '..o.title,W,C.white)
    text(fmt('First five %s    Last five %s    Medians',U.formatLap(o.early),U.formatLap(o.late)),W,C.dim)
    local source=o.model and 'modelled target' or 'reference'
    local who=o.skill.own and 'You' or 'Against the '..source..', you'
    text(fmt('%s %s on a typical pass. The pattern appeared %d times. Median gap to the %s was %.2f s.',
      who,o.fact,o.hits,source,o.gap/1000),W)
    text(o.cue,W,C.yellow)
    local warmup=#o.base==3 and 0 or 3
    strip(W,warmup,0)
    text((warmup==3 and 'Start with three Solo laps. ' or 'Your last three Solo laps set the target. ')
      ..fmt('Two laps with help at T%d only. Then three Solo laps. Compare your exits.',o.k),W,C.dim)
    if o.context:find('?',1,true) then text('Some conditions unknown. Keep the same setup.',W,C.dim) end
    if app.settings.lessons==false then
      text('Enable focus lessons in Settings to try this.',W,C.yellow)
    elseif Sim.has['ui.button'] then
      if ui.button('Try two coached laps') and not p:accept(app) then
        text('Finish the current exercise or wait for lap timing first.',W,C.yellow)
      end
      if Sim.has['ui.sameLine'] then ui.sameLine() end
      if ui.button('Keep driving') then p:decline() end
    end
  else
    text(p.note and 'PRACTICE STOPPED' or 'SOLO RECHECK',W,C.cyan)
    text(p:summary(),W,p.last and p.last.held and C.green or C.white)
    if Sim.has['ui.button'] then
      if p.last and openTab then
        if ui.button('Review T'..p.last.k..' technique') then openTab('Learn',p.last.k) end
        if Sim.has['ui.sameLine'] then ui.sameLine() end
      end
      if ui.button('Close refresher') then p.note,p.last=nil,nil end
    end
  end
  if Sim.has['ui.separator'] then ui.separator() end
  return true
end

return Panel
