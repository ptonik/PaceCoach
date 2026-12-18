-- Driver tab. Technique is scored only on measured passes. A return or
-- transfer check is optional, starts parked and leaves the earned mode alone.
local Profile = require('src/profile')
local G, Sim, U = require('src/gfx'), require('src/sim'), require('src/util')
local C, Panel = G.colors, {}
local fmt = string.format

local function line(s, color)
  if color and Sim.has['ui.textColored'] then ui.textColored(s, color) else ui.text(s) end
end

local function note(s, w, color)
  for _, text in ipairs(U.wrapText(s, math.max(16, math.floor((w - 32) / 8)))) do line(text, color or C.dim) end
end

local function space()
  if Sim.has['ui.offsetCursorY'] then ui.offsetCursorY(6) else ui.text(' ') end
end

local function ratio(hit, n) return n > 0 and fmt('%d/%d',hit,n) or '--' end
local function window(i, mph)
  local v = Profile.skills[i].tolerance
  if i == 5 then return '+' .. v .. ' moves' end
  if i == 6 then return mph and fmt('%.1f mph down',v*.621371) or v .. ' km/h down' end
  return 'within ' .. v .. ' m'
end

local function tableView(p, W, mph)
  local cursor = Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY'] and ui.getCursor()
  local w = cursor and W - cursor.x*2 - 12 or 0
  local rich = w >= 320
  local x,y,span
  if rich then
    x,y,span = cursor.x + 14,cursor.y,w-28
    G.rect(cursor.x,y,cursor.x+w,y+196,C.cardBg,6)
    G.mark(x+1,y+13,1,C.cyan)
    G.text('IN RANGE',11,x+26,y+11,C.cyan)
    G.textRight('ALL',11,x+span*.78,y+11,C.dim)
    G.textRight('SOLO',11,x+span,y+11,C.dim)
  else
    line('IN RANGE     /     ALL     /     SOLO', C.cyan)
  end
  for i, skill in ipairs(Profile.skills) do
    local c = p.counts[i]
    local target = window(i, mph)
    local a,b = ratio(c.hit,c.n), ratio(c.soloHit,c.solo)
    if rich then
      local top = y + 32 + (i-1)*26
      if i == (p.selected or p.strongest or 1) then
        G.rect(x-8,top-2,x+span+8,top+22,C.focusBg,3)
        G.rect(x-8,top+1,x-5,top+19,C.cyan,1)
      end
      G.text(skill.name,G.fitSize(skill.name,14,span*.31),x,top+1,C.white)
      G.text(target,G.fitSize(target,12,span*.25),x+span*.32,top+3,C.dim)
      G.textRight(a,G.fitSize(a,14,span*.19),x+span*.78,top+1,C.white)
      G.textRight(b,G.fitSize(b,14,span*.20),x+span,top+1,C.cyan)
    else
      note(skill.name .. '  ' .. target .. '   ' .. a .. '   ' .. b, W)
    end
  end
  if rich then ui.offsetCursorY(202) end
end

local function detail(p, app, W)
  local i = p.selected or p.strongest or 1
  if ui.button('Previous skill') then i = U.wrapIndex(i-1,#Profile.skills) p.selected = i end
  ui.sameLine()
  if ui.button('Next skill') then i = U.wrapIndex(i+1,#Profile.skills) p.selected = i end
  local c, list = p.counts[i], {}
  for k, corner in ipairs(app.track and app.track.corners or {}) do
    local t = c.turns[k]
    if t and t.apex == corner.apexCell then list[#list+1] = 'T' .. k .. '  ' .. ratio(t.hit,t.n) end
  end
  line(Profile.skills[i].name .. '   /   this car and track', C.cyan)
  local v = app.identity and app.identity:view(app)
  local t = v and v.skills[i]
  if t and t.spot then
    note(fmt('T%d    %s',t.spot.k,t.spot.text),W,C.yellow)
  elseif t and t.reliable then
    note(fmt('%d of %d recent passes in range across %d turns.',t.hit,t.n,t.bends),W,C.green)
  elseif t and v.laps > 0 then
    note(t.n > 0 and 'No clear recent pattern yet.' or 'No recent samples for this skill.',W)
  end
  if #list == 0 then note('No measured passes here yet.',W)
  else note(table.concat(list,'     /     '),W,C.white) end
  note('Counts use clean passes against each local reference. References can change. Steering counts extra corrections.',W)
end

local function checks(p,app,W)
  if p.active then
    line(p:summary(), C.yellow)
    note('Complete three clear Solo laps. Any invalid lap or traffic ends this check.',W)
    if ui.button('Cancel check') then p:cancel(app) end
    return
  end
  if p.note then note(p.note,W,C.yellow) end
  if p.last then
    line('LAST CHECK', C.green)
    note(p.last,W,C.white)
    space()
  end
  if not p.path or app.playbackHelp then return end
  line('DRIVE WITHOUT PROMPTS', C.cyan)
  if app.recall or (app.settings and app.settings.repeatCorner) or (app.school and app.school.active)
      or (app.challenges and app.challenges.shot) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active) then
    note('Finish the active exercise before starting a check.',W)
    return
  end
  if not p.closed and (not app.recorder or (app.recorder.lap.filled or 0) == 0) then
    local title = p.baseline and p.days and p.days >= 7 and 'Start 7-day check' or 'Start cold check'
    if ui.button(title) then p:arm(app,'cold') return end
    if p.baseline then
      note('Compare your first three Solo laps with three earlier Solo laps here. Use similar fuel, tyres and settings.',W)
    else note('Record three clean Solo laps here to set a baseline for your next visit.',W) end
  else
    note('Next session, start a cold check before moving. Return after seven days to check retention.',W)
  end
  if p.source then
    if ui.button('Start transfer check') then p:arm(app,'transfer') return end
    note(fmt('Can you repeat each brake point within %d m across three Solo laps? Compare with %s in %s.',
      require('src/config').lesson.steadyBrakeM,p.source.track,p.source.car),W)
  else
    note('For a transfer check, set three clean Solo laps with measured braking here, then change cars or circuits.',W)
  end
end

function Panel.draw(app,W)
  local p = app.profile
  if not p then ui.text('Waiting for driver data.') return end
  if app.car and (app.car.speedKmh or 0) > 5 then ui.text('Review your profile when parked.') return end
  if not p.path or p.saved == false or p.readOnly then
    note(p.readOnly and 'The saved profile could not be read. The original is unchanged.'
      or 'Driver history is unavailable on disk.',W,C.orange)
  end
  checks(p,app,W)
  if p.active then return end
  space()
  line(fmt('HISTORY   /   %d %s   /   %d CAR-TRACK %s',p.sessions,p.sessions==1 and 'SESSION' or 'SESSIONS',
    p.combos,p.combos==1 and 'PAIR' or 'PAIRS'),C.cyan)
  note(p:pattern(),W,C.white)
  tableView(p,W,app.settings and app.settings.mph)
  detail(p,app,W)
  note('Every fraction shows passes in range out of measured passes. Small samples are tentative.',W)
end

return Panel
