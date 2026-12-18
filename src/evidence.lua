-- Test a driving change against a driver's own earlier pass. A positive
-- result is an association. More than one input can change at once.
local Evidence = {}
local minimumGain = require('src/config').lesson.betterMs
local function finite(n)
  return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

-- Compare speed at a FIXED position. The speed at brake onset can change
-- simply because the driver moved the marker along the straight.
function Evidence.matches(a, b)
  if not a or not b or a.traffic or b.traffic or a.id == 'offTrack' or b.id == 'offTrack'
      or a.reference ~= b.reference or (a.drill == true) ~= (b.drill == true) then return false end
  local x, y = a.detail, b.detail
  if not x or not y or x.context ~= y.context or x.offTrack or y.offTrack then return false end
  local left, right = x.approachKmh, y.approachKmh
  if left == nil and right == nil then left, right = x.entryKmh, y.entryKmh end
  return finite(left) and finite(right) and left > 0 and right > 0 and math.abs(left - right) <= 5
end

-- Metrics point in the direction of the hypothesis, not of lap time.
-- The minimum movement is a noise floor, not a recommended adjustment.
local tests = {
  brakeEarly = { 'brakeDiffM', -1, 2 }, brakeLate = { 'brakeDiffM', 1, 2 },
  noBrake = { 'peakBrake', -1, .05 }, noTrail = { 'releaseDiffM', -1, 2 },
  overSlow = { 'minDiffKmh', 1, 1 }, throttleLate = { 'throttleDiffM', -1, 2 },
  gasLift = { 'liftsDiff', -1, 1 }, coast = { 'coastDiffM', -1, 2 },
  busyHands = { 'reversalDiff', -1, 1 }, tooMuchLock = { 'lockDiffPct', -1, 5 },
  wide = { 'wideM', -1, .5 }, exitSlow = { 'exitDiffKmh', -1, 1 },
}

local function delta(a, b, field)
  if finite(a[field]) and finite(b[field]) then return b[field] - a[field] end
end

-- The two speed diagnoses are outcomes. Look for an accompanying change
-- in what the driver actually did, even on a much faster full lap.
local function action(a, b, id)
  local function changed(field, amount)
    return math.abs(delta(a, b, field) or 0) >= amount
  end
  if id == 'overSlow' and (delta(a, b, 'brakeDurationMs') or 0) <= -80 then return true end
  if changed('brakeEndRelM', 2) or changed('peakBrake', .05)
      or changed('wideM', .5) or changed('peakSteer', 5)
      or (not a.brakeClipped and not b.brakeClipped and changed('brakeRelM', 2)) then return true end
  return id == 'exitSlow' and (changed('throttleRelM', 2) or changed('fullRelM', 2)
    or changed('coastM', 2) or changed('lifts', 1))
end

function Evidence.compare(before, now, id)
  local out = { id = id, verified = false }
  local function result(status, why)
    out.status, out.why = status, why
    return out
  end
  if now and now.drill then return result('drill', 'Repeat mode ends at the exit. Check the following straight on a full lap.') end
  if not before then return result('baseline', 'Gather another clean pass with a similar approach speed.') end
  if not Evidence.matches(before, now) then
    return result('mismatch', 'The approaches or conditions differed. Try the same entry before judging the change.')
  end
  local a, b = before.detail, now.detail
  local criterion = tests[id]
  if not criterion then return result('missing', 'There is no measurable change to test yet.') end
  if (id == 'brakeEarly' or id == 'brakeLate') and (a.brakeClipped or b.brakeClipped or a.refBrakeClipped or b.refBrakeClipped) then
    return result('missing', 'Braking had already started at the first sample. The marker is uncertain.')
  end
  local field, sign, threshold = unpack(criterion)
  local d = delta(a, b, field)
  if not d then return result('missing', 'The recorded inputs are incomplete. Repeat the same approach.') end
  out.field, out.delta = field, d
  if d * sign < threshold or (field == 'brakeDiffM' or field == 'wideM'
      or field == 'releaseDiffM' or field == 'throttleDiffM') and math.abs(b[field]) >= math.abs(a[field]) then
    return result('unchanged', 'The target input did not move measurably closer to the reference.')
  end
  if (id == 'overSlow' or id == 'exitSlow') and not action(a, b, id) then
    return result('unchanged', 'Speed changed, but there is no clear input change to credit.')
  end
  if now.missingExit or before.missingExit or now.missingFinish or before.missingFinish
      or not finite(now.exitMs) or not finite(before.exitMs) or not finite(now.lossMs) or not finite(before.lossMs)
      or not finite(a.exitKmh) or not finite(b.exitKmh) then
    return result('missing', 'Missing split or exit speed. Make another measured pass.')
  end
  out.exitGainMs, out.gainMs = before.exitMs - now.exitMs, before.lossMs - now.lossMs
  out.exitGainKmh = b.exitKmh - a.exitKmh
  if out.exitGainKmh < -1 or out.exitGainMs < -20 then
    return result('tradeoff', 'The exit got worse. Check the line and speed out before keeping the change.')
  end
  if out.gainMs < minimumGain then
    return result('tradeoff', 'The segment gain was too small to keep. Check the time down the straight.')
  end
  -- Keep the interpretation modest when the intended adjustment was
  -- accompanied by another large input change.
  local brake = field == 'brakeDiffM' or field == 'peakBrake' or field == 'releaseDiffM'
    or math.abs(delta(a, b, 'brakeRelM') or 0) >= 8 or math.abs(delta(a, b, 'peakBrake') or 0) >= .15
  local power = field == 'throttleDiffM' or field == 'liftsDiff' or math.abs(delta(a, b, 'throttleRelM') or 0) >= 8
  local line = field == 'wideM' or math.abs(delta(a, b, 'wideM') or 0) >= 1.5
  out.mixed = (brake and power) or (brake and line) or (line and power)
  if out.mixed then
    return result('mixed', 'Several inputs changed together. The gain held, but the cause is uncertain.')
  end
  out.verified = true
  return result('supported', 'Similar approach, exit held and the gain lasted down the straight. Try to repeat it.')
end

-- Show what followed the suspected input. These are differences from
-- the reference, not a division of the loss into causal contributions.
function Evidence.chain(pass, mph)
  local d = pass and pass.detail
  if not d then return end
  local unit, scale = mph and 'mph' or 'km/h', mph and .621371 or 1
  local parts = {}
  local function marker(label, v)
    if finite(v) and math.abs(v) >= 2 then
      parts[#parts+1] = string.format('%s %+.0f %s', label, v * scale, unit)
    end
  end
  if finite(d.turnInLossMs) and finite(d.apexLossMs) and finite(pass.exitMs) then
    local function phase(label, ms)
      if math.abs(ms) >= minimumGain then
        parts[#parts+1] = string.format('%s %+.2f s', label, ms / 1000)
      end
    end
    phase('To turn-in', d.turnInLossMs)
    phase('To apex', d.apexLossMs - d.turnInLossMs)
    phase('To exit', pass.exitMs - d.apexLossMs)
  else
    marker('Approach', d.approachDiffKmh)
    marker('Minimum', d.minDiffKmh)
    if finite(d.exitDiffKmh) then marker('Exit', -d.exitDiffKmh) end
  end
  if not pass.drill and finite(pass.exitMs) and finite(pass.lossMs) then
    local straight = pass.lossMs - pass.exitMs
    if math.abs(straight) >= minimumGain then
      parts[#parts+1] = string.format('Straight %+.2f s', straight / 1000)
    end
  end
  if #parts > 0 then return table.concat(parts, ' / ') end
end

return Evidence
