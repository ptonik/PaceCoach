-- Turns the files the app writes during a real session back into something
-- the stand-in game can drive, so the session can be replayed and looked at.
--
--   <track>__<car>.session.txt   the last laps of the session (always needed)
--   <track>__<car>.txt           the saved laps: the teacher lap comes from here
--
-- The app is then run over those laps again. What it says is what the
-- current version makes of them, which can differ from what was heard in
-- the car; lock-ups, slides and track limits are not in the files at all.

local here = debug.getinfo(1, 'S').source:sub(2):match('^(.*)/[^/]*$') or '.'
local root = here .. '/..'
package.path = root .. '/?.lua;' .. package.path

local config = require('src/config')
local Track = require('src/track')
local Reference = require('src/reference')

local Real = {}

-- Saved positions use the game's spline, replay turns use a driven line.
-- Match in normalized lap space. Multiplication keeps a midpoint tie exact
-- even when the stand-in resamples the replay onto a different grid.
function Real.applyNames(track, data)
  for i, c in ipairs(track.corners) do
    c.tag, c.name, c.nickname = 'T' .. i, 'T' .. i, nil
  end
  if not data.names or not next(data.names) then
    require('src/circuit_names').apply(track, data.track, nil)
    return
  end
  local span, claimed = track.n * data.n, {}
  for cell, row in pairs(data.names) do
    if type(cell) == 'number' and cell >= 1 and cell <= data.n and type(row) == 'table' then
      local pick, best = nil, math.huge
      for _, c in ipairs(track.corners) do
        if c.dir == row.dir then
          local d = math.abs((c.apexCell - 1) * data.n - (cell - 1) * track.n)
          local gap = math.min(d, span - d)
          if gap < best then best, pick = gap, c
          elseif gap == best then pick = nil end
        end
      end
      if pick and best * track.lengthM <= 45 * span then
        -- Two labels converged on one reconstructed bend. Leave its number
        -- alone rather than depending on hash table iteration order.
        if claimed[pick] == nil then claimed[pick] = row.label
        else claimed[pick] = false end
      end
    end
  end
  for c, label in pairs(claimed) do
    if label then c.nickname, c.name = label, c.tag .. ' · ' .. label end
  end
end

-- laps, valid, help and quality share a one-based replay index. The last
-- three are historical facts, never derived from reconstructed telemetry.
function Real.load(sessionText, comboText)
  local session, why = Reference.decode(sessionText)
  if not session then return nil, 'session file: ' .. tostring(why) end
  local n = session.n
  local names = {}
  for name in pairs(session.laps) do names[#names + 1] = name end
  table.sort(names)
  if #names == 0 then return nil, 'the session file holds no complete laps' end
  local laps = {}
  for i, name in ipairs(names) do laps[i] = session.laps[name] end

  local teacher
  local combo = comboText and Reference.decode(comboText)
  if combo and combo.n == n and combo.track == session.track and combo.car == session.car then
    teacher = combo.laps.teacher
    if teacher and not teacher.valid then teacher = nil end
  end

  -- The track as the game described it: the teacher follows the ideal line
  -- closely, so its path stands in for it; failing that, the fastest lap.
  local best
  for _, lap in ipairs(laps) do
    if lap.valid and (not best or lap.timeMs < best.timeMs) then best = lap end
  end
  -- An invalid lap can supply geometry, but never a personal best or ghost.
  local lineLap = teacher or best or laps[1]
  local mirror = session.left == -1
  local sx = mirror and -1 or 1
  local points = {}
  for i = 1, n do points[i] = { x = lineLap.x[i] * sx, z = lineLap.z[i] } end
  local world = Track.build(points, { cfg = config.track, leftSign = 1 })
  local metadata = { track = session.track, n = n, names = session.names }
  Real.applyNames(world, metadata)

  local store = {}
  if teacher then
    store['C:/Users/me/Documents/Assetto Corsa/PaceCoach/ks_synthetic-rect__test_car.txt'] =
      Reference.encode({ track = 'ks_synthetic-rect', car = 'test_car', n = n, laps = { teacher = teacher } })
  end

  -- Each lap as 60 samples a second, with how far it ran from the line.
  local samples, dt = {}, 1 / 60
  local out = { world = world, store = store, samples = samples, laps = {}, valid = {},
    labelTrack = function(track) Real.applyNames(track, metadata) end,
    help = {}, quality = {}, helpMap = {}, reference = teacher or best,
    teacherMs = teacher and teacher.timeMs or nil,
    fake = { mirror = mirror, lengthM = (n > config.grid.minCells and n < config.grid.maxCells) and n * config.grid.cellM or nil } }
  local function at(arr, j, f)
    local nxt = (j % n) + 1
    return arr[j] + (arr[nxt] - arr[j]) * f
  end
  for li, lap in ipairs(laps) do
    out.laps[li] = lap.timeMs
    out.helpMap[li] = lap.helpMap
    out.valid[li], out.help[li], out.quality[li] = lap.valid, lap.help, lap.quality
    local off = {}
    for i = 1, n do
      local a, b = points[i], points[(i % n) + 1]
      local dx, dz = b.x - a.x, b.z - a.z
      local len = math.sqrt(dx * dx + dz * dz)
      off[i] = (len > 1e-6) and ((lap.x[i] * sx - a.x) * -dz + (lap.z[i] - a.z) * dx) / len or 0
    end
    local j, tt = 1, 0
    while tt * 1000 < lap.timeMs do
      local ms = tt * 1000
      while j < n and lap.t[j + 1] <= ms do j = j + 1 end
      local t0 = lap.t[j]
      local t1 = (j < n) and lap.t[j + 1] or lap.timeMs
      local f = (t1 > t0) and math.max(0, math.min(1, (ms - t0) / (t1 - t0))) or 0
      local v = (j < n) and at(lap.v, j, f) or lap.v[j]
      samples[#samples + 1] = {
        pos = math.min(0.999999, (j - 1 + f) / n), t = ms, lapCount = li - 1, dt = dt,
        v = v, speedMs = v / 3.6,
        gas = (j < n) and at(lap.gas, j, f) or lap.gas[j], brake = (j < n) and at(lap.brake, j, f) or lap.brake[j],
        steer = (j < n) and at(lap.steer, j, f) or lap.steer[j], gear = lap.gear[j],
        offLeftM = (j < n) and at(off, j, f) or off[j],
        prevLapMs = (li > 1) and laps[li - 1].timeMs or 0,
      }
      tt = tt + dt
    end
  end
  -- A moment into the next lap, so the app gets to sum up the last one.
  local first, last = samples[1], laps[#laps]
  for k = 0, 45 do
    samples[#samples + 1] = {
      pos = math.min(0.2, first.speedMs * k * dt / world.lengthM), t = k * dt * 1000, lapCount = #laps, dt = dt,
      v = first.v, speedMs = first.speedMs, gas = first.gas, brake = first.brake, steer = first.steer,
      gear = first.gear, offLeftM = first.offLeftM, prevLapMs = last.timeMs,
    }
  end
  return out
end

return Real
