-- Compares one pass through a corner with the benchmark and picks the single
-- most useful thing to say about it. Pure logic: no game API, standard Lua.
--
-- A chronological chain gives the driver a hypothesis to test. Prefer a
-- downstream issue when the earlier difference never cost time at the exit.

local Coach = {}

-- ref, got: results of Metrics.measure for the benchmark and for this pass.
-- extra: { wideM = metres outside the benchmark line at the slowest point,
--          offTrack = bool, lossMs = optional full segment time loss }
-- cfg = config.coach
-- Returns { lossMs =, id =, value =, good = bool }.
-- ids: gain, ok, offTrack, brakeLate, brakeEarly, noBrake, noTrail, overSlow,
--      gasLift, throttleLate, coast, busyHands, tooMuchLock, wide, exitSlow, slower
-- extra.gamepad = true leaves the steering out of it (a stick is not a wheel).
function Coach.judge(ref, got, extra, cfg)
  extra = extra or {}
  local loss = extra.lossMs or (got.timeMs - ref.timeMs)
  local res = { lossMs = loss, good = false }

  if extra.offTrack then
    res.id = 'offTrack'
    return res
  end
  if loss <= cfg.gainMs then
    res.id, res.good = 'gain', true
    return res
  end
  if loss < cfg.minLossMs then
    res.id, res.good = 'ok', true
    return res
  end

  local minDiff = got.minKmh - ref.minKmh                      -- negative: slower
  local brakeDiff                                              -- positive: braked earlier
  if ref.brakeRelM and got.brakeRelM then brakeDiff = ref.brakeRelM - got.brakeRelM end

  -- A driver can brake earlier AND arrive ahead at the exit. If the loss
  -- appears only on the straight, diagnose the launch rather than moving
  -- the brake marker based on a correlation.
  local apexHeld = got.apexMs and ref.apexMs and got.apexMs - ref.apexMs < cfg.minLossMs
    and minDiff > -cfg.minSlowKmh
  local exitHeld = extra.lossMs and got.timeMs - ref.timeMs < cfg.minLossMs
  if (apexHeld or exitHeld) and ref.exitKmh - got.exitKmh >= cfg.exitSlowKmh then
    if got.lifts > ref.lifts then
      res.id = 'gasLift'
    elseif ref.throttleRelM and got.throttleRelM and got.throttleRelM - ref.throttleRelM >= cfg.throttleLateM then
      res.id, res.value = 'throttleLate', got.throttleRelM - ref.throttleRelM
    elseif got.coastM - ref.coastM >= cfg.coastM then
      res.id, res.value = 'coast', got.coastM - ref.coastM
    else
      res.id, res.value = 'exitSlow', ref.exitKmh - got.exitKmh
    end
  elseif not ref.brakeRelM and got.brakeRelM and got.peakBrake > 0.3 then
    res.id = 'noBrake'
  elseif brakeDiff and brakeDiff <= -cfg.brakeLateM and minDiff <= -cfg.minSlowKmh then
    res.id, res.value = 'brakeLate', -brakeDiff
  elseif brakeDiff and brakeDiff >= cfg.brakeEarlyM then
    res.id, res.value = 'brakeEarly', brakeDiff
  elseif ref.brakeEndRelM and got.brakeEndRelM and ref.brakeEndRelM >= cfg.trailMinM
      and ref.brakeEndRelM - got.brakeEndRelM >= cfg.trailShortM and minDiff <= -cfg.minSlowKmh then
    -- The benchmark carries the brake into the corner; this pass let go early.
    res.id, res.value = 'noTrail', ref.brakeEndRelM - got.brakeEndRelM
  elseif minDiff <= -cfg.minSlowKmh then
    res.id, res.value = 'overSlow', -minDiff
  elseif got.lifts > ref.lifts then
    res.id = 'gasLift'
  elseif ref.throttleRelM and got.throttleRelM
      and got.throttleRelM - ref.throttleRelM >= cfg.throttleLateM then
    res.id, res.value = 'throttleLate', got.throttleRelM - ref.throttleRelM
  elseif got.coastM - ref.coastM >= cfg.coastM then
    res.id, res.value = 'coast', got.coastM - ref.coastM
  elseif not extra.gamepad and got.steerReversals and ref.steerReversals
      and got.steerReversals - ref.steerReversals >= cfg.busyHandsExtra then
    res.id, res.value = 'busyHands', got.steerReversals - ref.steerReversals
  elseif not extra.gamepad and got.peakSteer and ref.peakSteer and ref.peakSteer >= cfg.lockMinDeg
      and got.peakSteer >= ref.peakSteer * cfg.lockRatio and minDiff <= 0 then
    -- More steering than the corner needs, and no faster for it: the front is scrubbing.
    res.id, res.value = 'tooMuchLock', (got.peakSteer / ref.peakSteer - 1) * 100
  elseif extra.wideM and extra.wideM >= cfg.lineM then
    res.id, res.value = 'wide', extra.wideM
  elseif ref.exitKmh - got.exitKmh >= cfg.exitSlowKmh then
    res.id, res.value = 'exitSlow', ref.exitKmh - got.exitKmh
  else
    res.id = 'slower'
  end
  return res
end

-- The same comparison as plain numbers, for the lesson plan and the skill
-- scores. A field is nil when it cannot be measured in this corner.
--   brakeDiffM     positive: braked earlier than the benchmark
--   minDiffKmh     negative: slower at the slowest point
--   throttleDiffM  positive: back on the throttle later
--   exitDiffKmh    positive: slower at the exit
function Coach.detail(ref, got, extra)
  extra = extra or {}
  local d = {
    measured = true, context = extra.context,
    approachKmh = got.approachKmh, entryKmh = got.entryKmh, turnInKmh = got.turnInKmh,
    exitKmh = got.exitKmh, brakeKmh = got.brakeKmh, minKmh = got.minKmh,
    brakeRelM = got.brakeRelM, brakeEndRelM = got.brakeEndRelM, brakeClipped = got.brakeClipped, refBrakeClipped = ref.brakeClipped,
    brakeDurationMs = got.brakeDurationMs,
    throttleRelM = got.throttleRelM, fullRelM = got.fullRelM, peakBrake = got.peakBrake,
    lifts = got.lifts, coastM = got.coastM, minRelM = got.minRelM,
    lossMs = extra.lossMs or got.timeMs - ref.timeMs,
    exitMs = got.timeMs - ref.timeMs,
    braking = ref.brakeRelM ~= nil,
    minDiffKmh = got.minKmh - ref.minKmh,
    exitDiffKmh = ref.exitKmh - got.exitKmh,
    wideM = extra.wideM,
    offTrack = extra.offTrack == true,
  }
  if not extra.gamepad then d.steerReversals, d.peakSteer = got.steerReversals, got.peakSteer end
  if ref.turnInMs and got.turnInMs then d.turnInLossMs = got.turnInMs - ref.turnInMs end
  if ref.apexMs and got.apexMs then d.apexLossMs = got.apexMs - ref.apexMs end
  if ref.approachKmh and got.approachKmh then d.approachDiffKmh = got.approachKmh - ref.approachKmh end
  if ref.brakeRelM and got.brakeRelM then d.brakeDiffM = ref.brakeRelM - got.brakeRelM end
  if ref.throttleRelM and got.throttleRelM then d.throttleDiffM = got.throttleRelM - ref.throttleRelM end
  if ref.brakeEndRelM and got.brakeEndRelM then d.releaseDiffM = ref.brakeEndRelM - got.brakeEndRelM end
  if ref.coastM and got.coastM then d.coastDiffM = got.coastM - ref.coastM end
  if ref.lifts and got.lifts then d.liftsDiff = got.lifts - ref.lifts end
  if not extra.gamepad and ref.peakSteer and ref.peakSteer > 0 and got.peakSteer then
    d.lockDiffPct = (got.peakSteer / ref.peakSteer - 1) * 100
  end
  if not extra.gamepad and ref.steerReversals and got.steerReversals then
    d.reversalDiff = got.steerReversals - ref.steerReversals       -- positive: more corrections
  end
  return d
end

return Coach
