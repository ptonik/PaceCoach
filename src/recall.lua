-- Optional one-lap exercise. Freeze the driver's own comparison before
-- the attempt, even if a faster lap gets saved while waiting for the line.
-- This never changes the driver's saved HUD, voice or driving-line settings.
local U = require('src/util')
local cfg = require('src/config').recall
local Recall = {}

local function speedAtExit(lap, cell)
  if not lap or not lap.v or not lap.t or not cell then return end
  local speed = lap.v[cell]
  if type(speed) ~= 'number' or not (speed > 0 and speed < math.huge) then return end
  -- The recorder patches small holes with the preceding sample. Do not
  -- ask the driver to judge a speed that was filled in this way.
  local prior = cell == 1 and lap.n or cell - 1
  if not lap.t[cell] or lap.t[cell] == lap.t[prior] then return end
  return speed
end

function Recall.arm(app, k)
  local c = app.track and app.track.corners[k]
  local lap = app.best
  if (app.challenges and app.challenges.shot) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active) or (app.profile and app.profile.active) or (app.school and app.school.active) then return false end
  if app.recall or (app.pendingLap and app.pendingLap.lap.recall)
      or not c or app.settings.repeatCorner or not lap or not lap.valid then return false end
  local speed = speedAtExit(lap, c.endCell)
  if not speed then return false end
  app.recall = { k = k, name = c.name, cell = c.endCell, speed = speed, timeMs = lap.timeMs, active = false }
  app.recallResult = nil
  return true
end

function Recall.cancel(app)
  if not app.recall then return end
  app.recall = nil
  app.recallResult = { note = 'Memory lap cancelled. Your usual cues are back.' }
end

-- Called immediately on crossing. The official time and validity arrive
-- a few frames later, so attach the exercise to precisely the lap we drove.
function Recall.cross(app, done)
  local r = app.recall
  if not r then return end
  if r.active then
    done.recall = r
    app.recall = nil
  else
    r.active = true
  end
  app.tip, app.liveCue = nil, nil
end

function Recall.grade(app, lap)
  local r = lap.recall
  if not r then return end
  lap.recall = nil
  local speed = speedAtExit(lap, r.cell)
  if not lap.complete or not speed then
    app.recallResult = { note = 'Missing timing or exit data. Try another complete lap.' }
  elseif not lap.valid then
    app.recallResult = { note = 'This lap did not count. Try a clean lap before comparing speeds.' }
  elseif r.traffic then
    app.recallResult = { note = 'Traffic changed the lap. Try the exercise again on a clear track.' }
  else
    local diff = speed - r.speed
    local answer = math.abs(diff) <= cfg.closeKmh and 'close' or (diff > 0 and 'faster' or 'slower')
    app.recallResult = { name = r.name, k = r.k, speed = speed, baseline = r.speed, answer = answer,
      timeMs = lap.timeMs, gapMs = lap.timeMs - r.timeMs }
  end
end

-- Answer once. Describing the sign of a small difference as "close" is
-- deliberate. An extra tenth of a km/h is not the skill being tested.
function Recall.answer(r, choice)
  if not r or not r.answer or r.choice then return end
  if choice == 'faster' or choice == 'close' or choice == 'slower' or choice == 'reveal' then
    r.choice = choice
  end
end

function Recall.summary(r, mph)
  local factor, unit = mph and 0.621371 or 1, mph and 'mph' or 'km/h'
  local text = string.format('%s exit   %.1f vs %.1f %s on your best when you chose the exercise. Lap gap %s s.',
    r.name, r.speed * factor, r.baseline * factor, unit, U.formatDelta(r.gapMs))
  local body
  if r.answer == 'faster' and r.gapMs > 0 then
    body = 'More speed out, a slower lap. Check the entry and the rest of the lap before keeping the change.'
  elseif r.answer == 'slower' and r.gapMs < 0 then
    body = 'A quicker lap despite a slower exit. Look for gains elsewhere before crediting this corner.'
  elseif r.answer == 'slower' then
    body = 'Try a guided pass. Compare where you start unwinding the wheel and picking up the throttle.'
  elseif r.answer == 'faster' then
    body = 'You carried more speed out. Try repeating the same inputs to see if the gain holds.'
  else
    body = 'The two exit speeds were close. Try the same line again and check how consistently you can hit it.'
  end
  return text, body
end

return Recall
