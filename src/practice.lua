-- A single practice brief for the pit board and the saved report. Explain
-- the last completed attempt in the same units the driver sees on the HUD.
local U = require('src/util')
local S = require('src/strings')
local cfg = require('src/config').lesson
local P = {}
local L = S.practice

local function speed(dv, mph)
  local v = U.round(math.abs(dv) * (mph and 0.621371 or 1))
  if v == 0 then return L.level end
  return string.format('%d %s %s', v, mph and 'mph' or 'km/h', dv > 0 and L.up or L.down)
end

local function distance(diff)
  local m = U.round(math.abs(diff))
  if m == 0 then return L.onMark end
  return string.format('%d m %s', m, diff > 0 and L.early or L.late)
end

-- Positive brakeDiffM means early. Positive throttleDiffM means late,
-- and positive exitDiffKmh means slower. Never reward a shortcut.
function P.evidence(res, mph)
  if not res then return nil end
  if res.traffic then return S.coach.traffic end
  if res.id == 'offTrack' then return L.invalid end
  if not res.verdict then return L.pending end
  local d = res.detail
  if not d then return nil end
  local first
  if res.id == 'overSlow' and d.minDiffKmh then
    first = L.minimum .. speed(d.minDiffKmh, mph)
  elseif d.throttleDiffM and (res.id == 'throttleLate' or res.id == 'gasLift' or not d.brakeDiffM) then
    first = L.power .. distance(-d.throttleDiffM)
  elseif d.brakeClipped then
    first = 'Brake already on at split start'
  elseif d.brakeDiffM then
    first = L.brake .. distance(d.brakeDiffM)
  elseif d.minDiffKmh then
    first = L.minimum .. speed(d.minDiffKmh, mph)
  end
  if not d.exitDiffKmh then return first end
  return (first and first .. '   /   ' or '') .. L.exit .. speed(-d.exitDiffKmh, mph)
end

function P.brief(app)
  local lesson = app.lesson
  local f = app.settings.lessons and app.judged and lesson and lesson.focus
  local c = f and app.track.corners[f.k]
  if not c then return nil end
  local b = {
    corner = c, title = c.name .. '    ' .. S.severity[c.severity] .. ' ' .. S.dir[c.dir],
    action = app.focusText(f), proof = P.evidence(app.cornerResults[f.k], app.settings.mph),
    have = f.streak, need = cfg.masterStreak,
  }
  if f.steady then
    b.goal = string.format(L.steady, cfg.steadyBrakeM * cfg.steadyDoneFrac, cfg.steadyOf)
    b.have, b.need = nil, nil
  elseif f.push then
    b.goal = string.format(L.push, cfg.pushTries)
    b.have, b.need = f.tries, cfg.pushTries
  elseif f.recovery or f.resume then
    b.goal = f.resume and L.resume or string.format(L.recovery, cfg.masterStreak)
    if f.resume then b.have, b.need = nil, nil end
  else
    local exitMs, fullMs = lesson:thresholds(f)
    local repeatOn = app.settings.repeatCorner
    -- Whole milliseconds avoid rounding a marginal miss into a success.
    local template = repeatOn and L.repeatGoal or math.floor(exitMs) == math.floor(fullMs) and L.sameGoal or L.goal
    b.goal = string.format(template, cfg.masterStreak, math.floor(exitMs), math.floor(fullMs))
  end
  return b
end

return P
