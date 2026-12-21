-- Keep yesterday's hints sealed until the driver chooses how to start.
-- A cold check is always opt-in. Driving off resumes the previous mode.
local G, Sim = require('src/gfx'), require('src/sim')
local Study, U = require('src/study'), require('src/util')
local C = G.colors
local Return = {}
Return.__index = Return

local function stationary(app)
  return (app.car.speedKmh or 0) <= 1 and not app.car.ai
end

function Return.new(app)
  local p = app.profile
  local offer = p and p.path and not p.readOnly and (p.baseline or p.days ~= nil)
    and Sim.has['ui.button'] and Sim.has['ui.sameLine'] and not app.settings.repeatCorner
    and not app.playbackHelp and app.state ~= 'noline'
  return setmetatable({ offer = offer and true or false }, Return)
end

function Return:waiting(app)
  return self.offer and not app.playbackHelp and stationary(app)
end

function Return:resume(app)
  self.offer = false
  -- Once a briefing is visible this can no longer be a blind return.
  app.profile.closed = true
end

function Return:arm(app)
  if not self:waiting(app) or not app.profile:arm(app,'cold') then return false end
  self.test, self.offer = app.profile.active, false
  self.previous = Study.previous(app)
  app.tip, app.liveCue, app.cueMode = nil, nil, 'solo'
  return true
end

function Return:update(app)
  local p = app.profile
  if self.offer then
    if app.playbackHelp or p.active then self.offer = false
    elseif not stationary(app) or p.closed or app.recorder.lap.filled > 0
        or app.state == 'noline' or app.settings.repeatCorner then self:resume(app) end
  end
  if p.active and p.active.kind == 'cold' and not self.test then self.test = p.active end
  if self.test and not self.previous then self.previous = Study.previous(app) end
  if self.test and p.active ~= self.test then
    if #self.test.rows == 3 and p.last then
      self.result = { text = p.last, rows = self.test.rows, title = self.test.title, previous = self.previous }
    end
    self.test = nil
  end
end

local function line(s,W)
  for _,l in ipairs(U.wrapText(s,math.max(18,math.floor((W-28)/8)))) do ui.text(l) end
end

local function title(app)
  local d = app.profile.days
  if not d then return 'BACK ON THE GRID' end
  if d == 0 then return 'BACK TODAY' end
  if d == 1 then return 'ONE DAY LATER' end
  return string.format('%d DAYS LATER', d)
end

-- Compact pit pass. No lap times or corner names are printed before the run.
local function card(W, cap, headline, description, rows, compact)
  if not (Sim.has['ui.getCursor'] and Sim.has['ui.offsetCursorY']) or W < 275 then
    ui.text(cap)
    line(headline,W)
    if not compact then line(description,W) end
    return
  end
  local p = ui.getCursor()
  local x,y,w = p.x,p.y,W-2*p.x-10
  local h = compact and 65 or 149
  local l,r = x+15,x+w-15
  G.rect(x,y,x+w,y+h,C.cardBg,7)
  G.mark(l,y+12,1,C.yellow)
  G.text(cap, G.fitSize(cap,12,w-71),l+27,y+9,C.yellow)
  G.text(headline,G.fitSize(headline,compact and 21 or 29,w-30),l,y+27,C.white)
  if not compact then
    G.text(description,G.fitSize(description,15,w-30),l,y+65,C.dim)
    local step = (w-30+6)/3
    for i=1,3 do
      local a = l+(i-1)*step
      local v = rows and rows[i]
      G.rect(a,y+97,a+step-6,y+135,C.tipBg,3)
      G.rect(a,y+97,a+step-6,y+100,v and C.green or C.faint,1)
      local t = v and U.formatLap(v.ms) or string.format('LAP  %02d',i)
      G.textCenter(t,G.fitSize(t,15,step-18),a+(step-6)*.5,y+107,v and C.green or C.dim)
    end
  end
  ui.offsetCursorY(h+7)
end

function Return:invite(app,W,hud)
  if not self:waiting(app) then return false end
  local small = hud and ui.windowSize().y < 218
  local prompt = app.profile.baseline and 'Three Solo laps. See what stuck.' or 'Three Solo laps. Set your first baseline.'
  card(W, title(app), small and 'Three quiet laps?' or 'Still got it?',prompt,nil,small)
  if ui.button('Test myself') then self:arm(app) end
  ui.sameLine()
  if ui.button('Resume coaching') then self:resume(app) end
  if not hud then
    line('Drive off to resume coaching. Choose the test before moving to keep your old notes hidden. Your spotter stays available.',W)
  end
  return true
end

function Return:panel(app,W,openTab)
  if self:invite(app,W,false) then return true end
  if self.test and app.profile.active then
    card(W,'SOLO   /   '..self.test.title:upper(),'Find your rhythm.',
      'Three clear laps. Notes unlock when you finish.',self.test.rows)
    if (app.car.speedKmh or 0) <= 5 and ui.button('Cancel check') then
      app.profile:cancel(app)
      self.test = nil
    end
    return true
  end
  local r = self.result
  if not r or (app.car.speedKmh or 0)>5 then return false end
  card(W,r.title:upper(),'Three on your own.','Your first three clean Solo times today.',r.rows)
  line(r.text,W)
  if r.previous then
    line('Last time   /   '..r.previous.name..'   '..r.previous.title,W)
    line(r.previous.question,W)
    if ui.button('Revisit '..r.previous.name) then
      self.result = nil
      openTab('Learn',r.previous.k)
    end
    ui.sameLine()
  end
  if ui.button('See driver profile') then self.result = nil openTab('Driver') end
  if ui.button('Continue') then self.result = nil openTab('Coach') end
  return true
end
return Return
