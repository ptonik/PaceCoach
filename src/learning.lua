-- Pit debrief for one corner. A diagnosis is a hypothesis to test, not a
-- claim that one input caused the entire gap. No simulator state or I/O.
local Lesson = require('src/lesson')
local cfg = require('src/config').lesson
local U = require('src/util')
local Evidence = require('src/evidence')
local Learning = {}

-- Sign makes a positive reading mean "more of this problem". Each rule
-- names one observed difference, one adjustment and one way to test it.
local rules = {
  brakeEarly = {
    title = 'Early braking', field = 'brakeDiffM',
    seen = 'You braked %s earlier', change = 'You braked %s later',
    why = 'Slowing too soon can cost time before the car even turns.',
    experiment = 'Move your brake marker %d m later. Keep the same pedal pressure.',
    repeatCue = 'Use that same brake marker again.',
    check = 'Did the gap shrink without losing exit speed or running wide?',
  },
  brakeLate = {
    title = 'Late braking', field = 'brakeDiffM', sign = -1,
    seen = 'You braked %s later', change = 'You braked %s earlier',
    why = 'Braking late can leave you slowing down when the car needs to turn.',
    experiment = 'Move your brake marker %d m earlier. Keep the same turn-in point.',
    repeatCue = 'Use that same brake marker again.',
    check = 'Did minimum speed rise while you stayed on line?',
  },
  noBrake = {
    title = 'A dab of brake', seen = 'You used the brake where the reference did not.',
    why = 'A short lift may be enough to settle the car at this approach speed.',
    experiment = 'Try a gentler brake application from the same marker.',
    check = 'Can you keep more speed and still hold your line?',
  },
  noTrail = {
    title = 'Brake release', field = 'releaseDiffM',
    seen = 'You came off the brake %s earlier', change = 'You released the brake %s later',
    why = 'An abrupt release can unload the front tyres as you turn.',
    experiment = 'Keep the same brake point. Ease out of the last bit of pressure more slowly.',
    repeatCue = 'Repeat that gradual brake release.',
    check = 'Does the car reach the same line with less speed loss?',
  },
  overSlow = {
    title = 'Speed through the turn', field = 'minDiffKmh', sign = -1, speed = true,
    seen = 'Your minimum speed was %s lower', change = 'Your minimum speed rose by %s',
    why = 'Extra slowing in the middle can leave you with more speed to regain.',
    experiment = 'Keep your line and ease out of the brake a little sooner.',
    repeatCue = 'Repeat the entry that gave you this minimum speed.',
    check = 'Did you carry that speed through the exit without going wide?',
  },
  gasLift = {
    title = 'A second lift', field = 'liftsDiff', unit = 'lift',
    why = 'Picking up power before the car is pointing out can force a second lift.',
    experiment = 'Wait until you start unwinding the wheel before squeezing the throttle.',
    repeatCue = 'Repeat the same throttle pickup.',
    check = 'Can you hold that squeeze to the exit and keep your exit speed?',
  },
  throttleLate = {
    title = 'Late throttle', field = 'throttleDiffM',
    seen = 'You picked up the throttle %s later', change = 'You picked up the throttle %s earlier',
    why = 'A delay here can cost speed all the way down the straight.',
    experiment = 'Try a light squeeze as soon as the steering starts to unwind.',
    repeatCue = 'Pick up the throttle at that same point.',
    check = 'Is the exit faster without an extra lift?',
  },
  coast = {
    title = 'Time between pedals', field = 'coastDiffM',
    seen = 'You coasted %s farther', change = 'You coasted %s less',
    why = 'A long pause between pedals can let speed bleed away.',
    experiment = 'Keep the same line. Shorten the pause before picking up power.',
    repeatCue = 'Repeat that shorter pause between pedals.',
    check = 'Did the coasting distance fall without losing exit speed?',
  },
  busyHands = {
    title = 'Steering corrections', field = 'reversalDiff', unit = 'correction',
    why = 'Repeated corrections can make the car take longer to settle.',
    experiment = 'Keep your entry speed. Aim for one smooth steering movement into the turn.',
    repeatCue = 'Repeat that steering rhythm.',
    check = 'Did you need fewer corrections while holding the same line?',
  },
  tooMuchLock = {
    title = 'Steering angle', field = 'lockDiffPct', unit = '%',
    seen = 'Your peak steering angle was %s greater', change = 'Peak steering fell by %s',
    why = 'If the front tyres are sliding, adding steering can scrub off speed.',
    experiment = 'Hold the same entry speed and try a slightly smaller steering angle.',
    repeatCue = 'Repeat that smaller steering input.',
    check = 'Can you reach the same line with less steering and no loss of speed?',
  },
  wide = {
    title = 'A wider line', field = 'wideM',
    seen = 'You ran %s wider', change = 'You were %s closer to the reference line',
    why = 'A wide middle can leave less room to open the steering on exit.',
    experiment = 'Pick a point on the inside kerb and aim for it at your usual speed.',
    repeatCue = 'Aim for that same point on the inside.',
    check = 'Does your line get closer to the reference without costing exit speed?',
  },
  exitSlow = {
    title = 'Exit speed', field = 'exitDiffKmh', speed = true,
    seen = 'You exited %s slower', change = 'You exited %s faster',
    why = 'A small speed deficit at the exit can grow into a bigger time gap.',
    experiment = 'Try unwinding the steering a little sooner once the car is pointing out.',
    repeatCue = 'Repeat that exit line.',
    check = 'Did exit speed rise without running out of track?',
  },
}

local function finite(x)
  return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function cause(p)
  if p.id == 'offTrack' or (p.detail and p.detail.offTrack) then return 'offTrack' end
  return p.id or 'unknown'
end

local function measure(p, id, rule)
  if not rule.field then return nil end
  local x = p.detail and p.detail[rule.field]
  if finite(x) then return x * (rule.sign or 1) end
  -- Coach.judge stores the magnitude (already sign-corrected) for its
  -- chosen cause only. A different diagnosis tells us nothing about it.
  if x == nil and p.id == id and finite(p.value) then return p.value end
end

local function speed(kmh, mph)
  local v = U.round(kmh * (mph and 0.621371 or 1))
  if v > 0 then return tostring(v) .. (mph and ' mph' or ' km/h') end
end

local function describe(rule, x, mph, changed)
  if not finite(x) or x <= 0 then return nil end
  local n = U.round(x)
  local label
  if rule.speed then
    label = speed(x, mph)
  elseif n > 0 then
    if rule.unit == 'lift' or rule.unit == 'correction' then
      local word = rule.unit .. (n == 1 and '' or 's')
      return string.format('You made %d %s %s', n, changed and 'fewer' or 'more', word)
    end
    label = tostring(n) .. (rule.unit or ' m')
  end
  if label then return string.format(changed and rule.change or rule.seen, label) end
end

local function gap(p)
  local loss = p.lossMs
  if not finite(loss) then return 'There is no reliable time gap for this pass.' end
  if math.abs(loss) < 5 then return 'Within 0.01 s of the reference.' end
  return string.format('%.2f s %s the reference.', math.abs(loss) / 1000, loss > 0 and 'behind' or 'ahead of')
end

local function review(id, title, observed, why, experiment, check, improved)
  return { id = id, title = title, observed = observed, why = why,
    experiment = experiment, check = check, improved = improved == true }
end

local function recovery(clean)
  return review('offTrack', clean and 'Back on track' or 'Track limits',
    clean and 'You stayed on track after going off here.' or 'You left the track on this pass.',
    'A trip off the circuit makes the times hard to compare.',
    clean and 'Use that same line again.' or 'Leave a little more room at the edge of the track.',
    'Can you put two clean passes together here?', clean)
end

-- Compare the most recent diagnosed miss with this attempt. Only credit
-- a measurable correction accompanied by a meaningful gain over equal splits.
local function progress(now, before, mph)
  local id = cause(before)
  local rule = rules[id]
  if not rule or not rule.field or not finite(before.lossMs) or not finite(now.lossMs) then return end
  if now.detail and now.detail.measured then
    local comparison = Evidence.compare(before, now, id)
    if not comparison.verified then return end
  end
  local gain = before.lossMs - now.lossMs
  if gain < cfg.betterMs then return end
  local old, new = measure(before, id, rule), measure(now, id, rule)
  if not old or not new or old <= 0 or new >= old then return end
  -- Going past the reference mark is not evidence that a line or braking
  -- error is fixed. Speeds, coast distance and counts can beat the target.
  if new < 0 and (id == 'wide' or id == 'brakeEarly' or id == 'brakeLate'
      or id == 'noTrail' or id == 'throttleLate') then return end
  local amount = old - new
  -- Both peak angles are expressed as a percentage over the same reference.
  if id == 'tooMuchLock' then amount = amount / (1 + old / 100) end
  local change = describe(rule, amount, mph, true)
  if not change then return end
  local a, b = before.detail and before.detail.exitDiffKmh, now.detail and now.detail.exitDiffKmh
  if id ~= 'exitSlow' and finite(a) and finite(b) then
    local delta = speed(math.abs(a - b), mph)
    if delta then change = change .. '. Exit speed ' .. (a > b and 'rose' or 'fell') .. ' by ' .. delta end
  end
  local split = now.drill and 'to the exit' or 'over the segment'
  return review(id, rule.title, change .. string.format('. You gained %.2f s %s vs last time.', gain / 1000, split),
    rule.why,
    rule.repeatCue, 'Can you match this time on two more clean passes?', true)
end

local function analyse(list, mph)
  local now, before = list[1], list[2]
  local id = cause(now)
  if id == 'offTrack' then return recovery(false) end
  local clean = id == 'gain' or id == 'ok'
  if before and cause(before) == 'offTrack' and clean then return recovery(true) end
  -- A new issue takes priority. "Slower" only means the reference is
  -- still quicker, so it can still be a step forward for this driver.
  if before and (clean or id == 'slower' or id == cause(before)) then
    local better = progress(now, before, mph)
    if better then return better end
  end
  local rule = rules[id]
  if rule then
    local x = measure(now, id, rule)
    local text = rule.field and describe(rule, x, mph, false) or nil
    if text or not rule.field then
      local observed = text and (text .. ' than the reference.') or rule.seen
      if finite(now.lossMs) and now.lossMs >= 5 then
        local where = now.drill and 'at the exit' or 'over the segment'
        observed = observed .. string.format(' You lost %.2f s %s.', now.lossMs / 1000, where)
      end
      -- A time gain with the same brake onset is a useful counterexample.
      -- The data cannot tell us whether pressure, line or another input helped.
      if (id == 'brakeEarly' or id == 'brakeLate') and before and cause(before) == id
          and finite(now.lossMs) and finite(before.lossMs) and before.lossMs - now.lossMs >= cfg.betterMs then
        local old = measure(before, id, rule)
        if old and math.abs(old - x) < 0.5 then
          local split = now.drill and 'to the exit' or 'over the segment'
          observed = string.format('You gained %.2f s %s with the same brake point. %s',
            (before.lossMs - now.lossMs) / 1000, split, gap(now))
          local clipped = now.detail and now.detail.brakeClipped or before.detail and before.detail.brakeClipped
          if clipped then
            observed = string.format('You gained %.2f s %s. We cannot confirm the same brake point.',
              (before.lossMs - now.lossMs) / 1000, split)
          end
          local held = review(id, clipped and 'Hold the marker' or 'Same marker, quicker pass', observed,
            'The brake point alone cannot explain this gain. Compare how you applied and released the pedal.',
            rule.repeatCue, 'Can you repeat the time and exit speed from that marker?')
          held.confirm = true
          return held
        end
      end
      local experiment = rule.experiment
      if id == 'brakeEarly' or id == 'brakeLate' then
        experiment = string.format(experiment, math.min(U.round(x), Lesson.stepM(x, cfg)))
      end
      return review(id, rule.title, observed, rule.why, experiment, rule.check)
    end
  end
  return review(id, clean and 'Set a baseline' or 'Check the pattern', gap(now),
    'Timing alone cannot tell us which input made the difference.',
    'Use one fixed turn-in marker on your next two passes.',
    'Compare the two clean times and exit speeds before changing anything else.')
end

-- Input is oldest first, already scoped to one corner. The panel displays
-- count / total separately. Traffic carries no vote and no time comparison.
function Learning.review(passes, mph)
  if not passes or #passes == 0 then return nil end
  local list = {}
  for i = #passes, math.max(1, #passes - 5), -1 do
    local p, first = passes[i], list[1]
    if first and (p.reference ~= first.reference or p.drill ~= first.drill
        or (p.detail and p.detail.context) ~= (first.detail and first.detail.context)) then break end
    if not p.traffic then list[#list + 1] = p end
  end
  if #list == 0 then return nil end
  local result = analyse(list, mph)
  local now, before = list[1], list[2]
  local d = now.detail
  if d and d.measured and result.id ~= 'offTrack' then
    local proof = now.evidence
    if not proof and before and rules[cause(before)] then
      proof = Evidence.compare(before, now, cause(before))
    end
    result.chain = Evidence.chain(now, mph)
    result.evidence = proof
    result.confidence = 'hypothesis'
    if (d.brakeClipped or d.refBrakeClipped) and (result.id == 'brakeEarly' or result.id == 'brakeLate') then
      if not result.confirm then result.observed = 'The trace starts under braking. ' .. gap(now) end
      result.why = 'The marker falls outside this trace. We cannot tell where braking started.'
      result.experiment = 'Hold a visible brake marker and repeat the same approach.'
      result.check = 'Can you match the exit and the split down the straight?'
      result.confidence = 'uncertain'
    elseif proof and (proof.status == 'mismatch' or proof.status == 'missing' or proof.status == 'drill') then
      result.why = proof.why
      result.confidence = 'uncertain'
      result.experiment = now.drill and 'Try this turn on a complete lap.' or 'Use the same line and match your approach speed.'
      result.check = 'Compare the exit speed and the next split on two clean passes.'
    elseif proof and proof.status == 'mixed' then
      result.why = proof.why
      result.experiment = 'Hold the other inputs steady. Repeat one change at a time.'
      result.check = 'Does the same gain survive on the straight?'
      result.confidence = 'mixed'
    elseif proof and proof.status == 'tradeoff' then
      result.why = proof.why
      result.experiment = 'Go back to your earlier marker. Hold the entry speed steady.'
      result.check = 'Check both the exit and the end of the straight.'
      result.confidence = 'uncertain'
    elseif proof and proof.verified then
      result.why = proof.why
      result.confidence = 'supported'
      if rules[proof.id] and proof.id ~= result.id then
        result.why = rules[proof.id].title .. ' improved on a matched approach. Other inputs need a separate check.'
      end
    elseif finite(d.approachDiffKmh) and math.abs(d.approachDiffKmh) > 5 then
      result.why = 'You arrived at a different speed. Some of this gap may come from the previous exit.'
      result.confidence = 'uncertain'
    elseif rules[result.id] then
      result.why = result.why .. ' Test this on a matched approach.'
    end
    if result.chain then result.observed = result.observed .. ' ' .. result.chain .. ' vs reference.' end
  end
  result.count, result.total = 0, #list
  for _, p in ipairs(list) do
    if cause(p) == result.id then result.count = result.count + 1 end
  end
  return result
end

function Learning.reminder(id)
  if id == 'checkMarker' then
    return 'Brake marker', 'Braking had already started in the recording. Can you identify the board you used?'
  end
  local rule = id == 'offTrack' and recovery(false) or rules[id]
  if rule then return rule.title, rule.check end
end

return Learning
