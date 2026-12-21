-- Arrival speed: will you make the next corner at the speed you carry now?
-- Pure logic: no game API, standard Lua only.
--
-- The co-driver says "brake" once, at the right place. This keeps watching
-- after that, every frame, against the same braking curve (plan.env):
--
--   approach   your brake point is close. fill runs from 0 to 1 and reaches 1
--              as the co-driver says "brake".
--   brake      shed speed. fill runs from 1 back to 0 as you reach the
--              corner's speed.
--   red        the braking still needed is more than the benchmark uses.
--   hot        it is more than the car is likely to have. This is the
--              "too fast" warning, given once per approach, before turn-in.
--
-- It also remembers the speed at turn-in of every pass. A corner you have left
-- the road in warns sooner until you have taken it cleanly at that speed, and
-- a speed you have already made it at is never called too fast.

local U = require('src/util')

local Entry = {}
Entry.__index = Entry

function Entry.new(track, cfg)
  local self = setmetatable({ track = track, cfg = cfg }, Entry)
  self.memory = {}                       -- corner -> { ok = m/s, off = m/s }
  self.counts = { hot = 0, hotOff = 0, off = 0, corners = {} }
  self.out = {}
  self:reset()
  return self
end

-- Call after a teleport or a restart. What was learned about corners stays.
function Entry:reset()
  self.latch, self.through, self.last = nil, nil, nil
  self.warned, self.hotT = nil, 0
  self:_clear()
end

function Entry:_clear()
  local out = self.out
  out.phase, out.fill, out.need = 'off', 0, 0
  out.red, out.hot, out.corner, out.offMs = false, false, nil, nil
end

-- The reason to slow down next: the first place ahead where this speed meets
-- the braking curve, followed down to the slowest point behind it. Being over
-- the curve on the way out of a corner is not a reason to brake.
-- Returns cells to the brake point and the cell of the slowest point.
function Entry:_ahead(env, cell, v)
  local n, cfg = self.track.n, self.cfg
  local reach = math.min(n - 1, math.floor(cfg.aheadM / self.track.cellM))
  local minDrop = cfg.minDropKmh / 3.6
  local j = 0
  while j <= reach do
    if env[U.wrapIndex(cell + j, n)] <= v then
      local m = j
      while m < n and env[U.wrapIndex(cell + m + 1, n)] <= env[U.wrapIndex(cell + m, n)] + 1e-6 do m = m + 1 end
      if v - env[U.wrapIndex(cell + m, n)] >= minDrop then return j, U.wrapIndex(cell + m, n) end
      j = m + 1
    else
      j = j + 1
    end
  end
end

function Entry:_cornerAt(cell)
  local best, bestD
  for k, c in ipairs(self.track.corners) do
    local d = U.forward(cell, c.apexCell, self.track.n)
    d = math.min(d, self.track.n - d)
    if not bestD or d < bestD then best, bestD = k, d end
  end
  return best
end

function Entry:_row(k)
  local rows = self.counts.corners
  rows[k] = rows[k] or { hot = 0, off = 0 }
  return rows[k]
end

-- Remembers how the last corner went for the speed it was entered at.
function Entry:_follow(cell, v, off, bench)
  local track, last = self.track, self.last
  self.last = cell
  local moved = last and U.forward(last, cell, track.n) or 0
  if moved > 50 then self.through = nil return end
  local t = self.through
  if t and off then
    local m = self.memory[t.k] or {}
    self.memory[t.k] = m
    -- Leaving the road after a slow entry is some other mistake.
    if not t.slow then
      m.off = math.min(m.off or math.huge, t.v)
      if m.ok and m.ok >= m.off then m.ok = nil end
    end
    self.counts.off = self.counts.off + 1
    self:_row(t.k).off = self:_row(t.k).off + 1
    if t.warned then self.counts.hotOff = self.counts.hotOff + 1 end
    self.through, t = nil, nil
  end
  local entered
  if moved > 0 then
    for k, c in ipairs(track.corners) do
      local d = U.forward(last, c.startCell, track.n)
      if d > 0 and d <= moved then entered = k end
    end
  end
  local done = t and U.forward(track.corners[t.k].startCell, cell, track.n) * track.cellM
    >= track.corners[t.k].lengthM + self.cfg.exitPadM
  if t and (entered or done) then
    local m = self.memory[t.k] or {}
    self.memory[t.k] = m
    m.ok = math.max(m.ok or 0, t.v)
    if m.off and m.ok >= m.off then m.off = nil end     -- made it at that speed after all
    self.through = nil
  end
  if entered and not off then
    self.through = { k = entered, v = v, warned = self.warned == entered,
      slow = bench and v < bench[track.corners[entered].startCell] * self.cfg.slowEntry }
  end
end

-- inp: { cell =, v = m/s, off = more than two wheels off the road,
--        plan = with env (m/s per cell), brakeMs2 = braking the plan assumes,
--        bestMs2 = the hardest braking this driver has shown in this car,
--        bench = true when the plan comes from a benchmark lap and not a guess,
--        leadS = how long before the brake point the co-driver says "brake" }
-- Returns out and, once per approach, the corner index to warn about.
function Entry:update(inp, dt)
  local out, cfg, track = self.out, self.cfg, self.track
  local n, cellM = track.n, track.cellM
  local cell, v = inp.cell, inp.v
  local env, a = inp.plan and inp.plan.env, inp.brakeMs2
  self:_follow(cell, v, inp.off, inp.bench and env or nil)
  if not env or not a or a <= 0 or #track.corners == 0 or v * 3.6 < cfg.minKmh or inp.off then
    self.latch, self.hotT = nil, 0
    self:_clear()
    return out
  end

  local latch = self.latch
  if latch then
    latch.vMin = env[latch.cell]                        -- the plan can be rebuilt on the way in
    if U.forward(cell, latch.cell, n) > n / 2 or v <= latch.vMin + cfg.doneKmh / 3.6
        or v < cfg.early * env[cell] then
      self.latch, latch = nil, nil
    end
  end
  if not latch then
    local j, slowest = self:_ahead(env, cell, v)
    local tB = j and j * cellM / v - (inp.leadS or 0)
    if not j or tB > cfg.fillS then
      self.hotT = 0
      self:_clear()
      return out
    end
    local k = self:_cornerAt(slowest)
    if self.warned and self.warned ~= k then self.warned = nil end
    if tB > 0 then
      self:_clear()
      out.phase, out.fill, out.corner = 'approach', 1 - tB / cfg.fillS, k
      self.hotT = 0
      return out
    end
    latch = { k = k, cell = slowest, vMin = env[slowest], v0 = v }
    self.latch = latch
  end

  local k, c = latch.k, track.corners[latch.k]
  local toMin, toStart = U.forward(cell, latch.cell, n), U.forward(cell, c.startCell, n)
  local before = toStart > 0 and toStart <= toMin       -- not turned in yet
  -- need: against the plan's braking. can: against the best this car has shown.
  local need, can, judged = 0, 0, false
  local best = math.max(a, (inp.bestMs2 or 0) * cfg.bestShare)
  local function ask(cells, target)
    local d = cells * cellM
    if d < cfg.minRoomM then return end
    judged = true
    if v > target then
      local over = (v * v - target * target) / (2 * d)
      need, can = math.max(need, over / a), math.max(can, over / best)
    end
  end
  ask(toMin, latch.vMin)
  if before then ask(toStart, env[c.startCell]) end

  local late = inp.bench and cfg.late or cfg.lateGuess
  local red = need > (out.red and late - cfg.slack or late)
  if not judged then red = out.red and v > latch.vMin * cfg.stillFast end
  local memory = self.memory[k]
  local offMs = memory and memory.off
  local hot = false
  if before and judged then
    -- The slowest this car could still be at turn-in from here.
    local turnIn = math.sqrt(math.max(0, v * v - 2 * best * toStart * cellM))
    if inp.bench then
      hot = can > (offMs and cfg.overAfterOff or cfg.over)
    elseif offMs then
      -- No lap to trust yet, but this driver has shown what is too fast here.
      hot = turnIn >= offMs - cfg.offSlackKmh / 3.6 and need > late
    end
    if memory and memory.ok and turnIn <= memory.ok then hot = false end
  end
  self.hotT = hot and self.hotT + dt or 0

  out.phase, out.corner, out.need, out.red = 'brake', k, need, red
  out.fill = U.clamp((v - latch.vMin) / math.max(1, latch.v0 - latch.vMin), 0, 1)
  out.hot = (self.warned == k and red) or self.hotT >= cfg.hotHoldS
  out.offMs = offMs
  if self.hotT >= cfg.hotHoldS and self.warned ~= k then
    self.warned = k
    self.counts.hot = self.counts.hot + 1
    self:_row(k).hot = self:_row(k).hot + 1
    return out, k
  end
  return out
end

return Entry
