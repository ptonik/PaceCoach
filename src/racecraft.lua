-- Session-only observation. Nothing here changes the car, cues or lap grade.
-- Compare the same offline AI slot at three markers on the player's lap.
local Racecraft = {}
Racecraft.__index = Racecraft

Racecraft.plans = {
  { name = 'Follow', prompt = 'Follow at a comfortable distance. Keep your own braking marker in sight.',
    review = 'Where did the gap close? Could you see your braking marker throughout?' },
  { name = 'Share', prompt = 'If you find yourself side by side, leave space through the exit. Let the other car go if needed.',
    review = 'Watch the replay from above. Did both cars still have room at the exit?' },
  { name = 'Order change', prompt = 'Review a natural change of order. Never force a pass to collect a result.',
    review = 'In the replay, when did you have room to return to your usual line?' },
}

function Racecraft.new()
  return setmetatable({}, Racecraft)
end

local function finite(x)
  return type(x) == 'number' and math.abs(x) < math.huge
end

function Racecraft:blocked(app)
  if app.playbackHelp or (app.sim and app.sim.replay) then return 'Unavailable during playback.' end
  if not app.sim or app.sim.online ~= false then return 'Requires a confirmed offline session.' end
  if not app.track or not app.track.corners or not app.recorder then return 'Waiting for a mapped track.' end
  if app.recall or (app.school and app.school.active) or (app.settings and app.settings.repeatCorner)
      or (app.plateau and app.plateau.active) or (app.challenges and app.challenges.shot)
      or (app.profile and app.profile.active) then return 'Finish the other exercise first.' end
  local h = app.support
  if h and (h.mode == 'solo' or h.next == 'solo' or h.mode == 'memory') then
    return 'Unavailable on Solo or Memory laps.'
  end
end

function Racecraft:reset(app)
  self.active, self.note = nil, nil
  if app and app.restarted then self.last = nil end
end

function Racecraft:start(app, plan)
  local s, t = app.car, app.track
  if self.active or not self.plans[plan] or not s or not finite(s.speedKmh) or s.speedKmh > 1
      or s.ai or self:blocked(app) then return false end
  local entries = {}
  -- A turn spanning two lap verdicts cannot be assessed here.
  for _, c in ipairs(t.corners) do
    if c.startCell < c.apexCell and c.apexCell < c.endCell then entries[c.startCell] = c end
  end
  if not next(entries) then self.note = 'No complete turn between timing lines.' return false end
  self.active = { plan = plan, track = t, entries = entries }
  self.note = nil
  return true
end

local function moving(s)
  return s and finite(s.pos) and s.pos >= 0 and s.pos < 1 and finite(s.speedKmh) and s.speedKmh >= 10
    and finite(s.x) and finite(s.y) and finite(s.z) and not s.inPit and not s.inPitlane
end

-- Spline separation is approximate, particularly on different lines. Check
-- world proximity too, and require lateral separation for an overlap sample.
local function measure(s, o, length)
  if not moving(o) or o.ai ~= true or not finite(o.index) or o.index < 1 or o.index % 1 ~= 0 then return end
  local gap = ((o.pos - s.pos + .5) % 1 - .5) * length
  local x, z = o.x - s.x, o.z - s.z
  if math.abs(gap) > 85 or x*x + z*z > 90*90 or math.abs(o.y - s.y) > 8 then return end
  local side = math.abs(z * s.lookX - x * s.lookZ)
  return gap, math.abs(gap) <= 3 and side >= 1.5 and side <= 6 and math.abs(o.y - s.y) < 1.5
end

local function enter(a, c, s, cars, n)
  local best
  for i = 1, n do
    local o = cars[i]
    local gap = measure(s, o, a.track.lengthM)
    if gap and (a.plan == 2 or gap > 5) and (not best or math.abs(gap) < math.abs(best.entry)) then
      best = { turn = c, index = o.index, entry = gap, overlap = 0, longest = 0 }
    end
  end
  return best
end

local function matches(plan, e)
  if not e.apex then return false end
  if plan == 1 then return not e.lostLead end
  if e.longest < .3 then return false end
  if plan == 2 then return e.sharedApex and e.sharedApex >= .3 end
  return e.exit < -5
end

local function sample(a, s, cars, n, dt, cell)
  local e, o = a.event
  for i = 1, n do
    if cars[i].index == e.index then o = cars[i] break end
  end
  local gap, beside = measure(s, o, a.track.lengthM)
  if not gap then a.event = nil return end
  if e.pos then
    local travel = ((o.pos - e.pos + .5) % 1 - .5) * a.track.lengthM
    local maxStep = 2 + o.speedKmh / 3.6 * dt * 2
    e.stale = travel <= 0 and (e.stale or 0) + dt or 0
    if e.stale > .15 or travel < -.5 or travel > maxStep or (o.x-e.x)^2 + (o.z-e.z)^2 > maxStep^2 then
      a.event = nil
      return
    end
  end
  e.pos, e.x, e.z = o.pos, o.x, o.z
  if gap <= 5 then e.lostLead = true end
  e.overlap = beside and e.beside and e.overlap + dt or 0
  e.beside, e.longest = beside, math.max(e.longest, e.overlap)
  if not e.apex and cell >= e.turn.apexCell then
    e.apex, e.sharing = gap, beside
  elseif not beside then e.sharing = false end
  if e.sharing then e.sharedApex = e.overlap end
  if cell >= e.turn.endCell then
    e.exit, e.speed = gap, s.speedKmh
    if matches(a.plan, e) then a.pending = e end
    a.event = nil
  end
end

function Racecraft:frame(app, s, cars, n, dt)
  local a = self.active
  if not a then return end
  local blocked = self:blocked(app)
  if blocked or app.track ~= a.track or app.jumped or app.restarted or s.ai then
    self:reset(app)
    self.note = blocked or 'Session or driver changed. Start again when parked.'
    return
  end
  local lap = app.recorder.lap
  if a.pending then
    -- The recorder swaps laps before AC supplies the final validity flag.
    if a.lap.complete == false then a.pending = nil else return end
  end
  if lap ~= a.lap then a.lap, a.event, a.pos = lap, nil, nil end
  if not lap or lap.invalid or lap.mixed or lap.help == 'solo' or lap.help == 'memory'
      or not moving(s) or not finite(s.lookX) or not finite(s.lookZ) or not cars or not n or n < 1
      or not finite(dt) or dt <= 0 or dt > .15 then
    a.event, a.pos = nil, nil
    return
  end
  local prev = a.pos
  local maxStep = 2 + 2*s.speedKmh*dt/3.6
  local jumped = prev and ((s.x-a.x)^2 + (s.z-a.z)^2 > maxStep^2)
  a.pos, a.x, a.z = s.pos, s.x, s.z
  if not prev or jumped or s.pos < prev or (s.pos-prev)*a.track.lengthM > maxStep then
    a.event = nil
    return
  end
  local cell = math.floor(s.pos * a.track.n) + 1
  if not a.event then
    for i = math.floor(prev * a.track.n) + 2, cell do
      local c = a.entries[i]
      if c and cell < c.apexCell then a.event = enter(a, c, s, cars, n) end
    end
  end
  if a.event then sample(a, s, cars, n, dt, cell) end
end

function Racecraft:finish(app, lap)
  local a = self.active
  if not a or a.lap ~= lap or not a.pending then return end
  local e = a.pending
  a.pending = nil
  if self:blocked(app) or lap.valid ~= true or not lap.complete or lap.mixed or lap.invalid
      or lap.help == 'solo' or lap.help == 'memory' or (lap.quality ~= 'traffic' and lap.quality ~= 'clean') then
    self.note = 'Lap excluded. Waiting for another turn on a valid lap.'
    return
  end
  self.last = { plan = a.plan, name = e.turn.name, index = e.index,
    entry = e.entry, apex = e.apex, exit = e.exit, speed = e.speed, overlap = a.plan == 2 and e.sharedApex or e.longest }
  self:reset(app)
end

return Racecraft
