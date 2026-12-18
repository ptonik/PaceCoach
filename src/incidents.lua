-- Pit coaching from the car's own signals, even before a reference lap.
-- A detector firing is evidence. Silence is not evidence of a clean pass.
local Mistakes = require('src/mistakes')

local Incidents = {}
Incidents.__index = Incidents
local WINDOW = 5

-- Give one experiment to try in the sim. A signal can have several causes.
local cards = {
  spin = {
    title = 'Settle the car', signal = 'Spin detected',
    why = 'A sudden change of pedal pressure can unsettle the rear.',
    experiment = 'Try releasing the brake in one smooth movement.',
    check = 'Can you hold the line twice without catching a slide?',
  },
  offtrack = {
    title = 'Leave a margin', signal = 'Track limits exceeded',
    why = 'A little room at the edge gives you space to correct.',
    experiment = 'Aim one tyre width inside the edge where you ran wide.',
    check = 'Keep all four tyres on the track for two passes.',
  },
  lockup = {
    title = 'Keep the wheels rolling', signal = 'Lock-up detected',
    why = 'A sliding front tyre gives you less steering control.',
    experiment = 'Try slightly less peak brake pressure at the same marker.',
    check = 'Can you turn in on line twice without a lock-up?',
  },
  oversteer = {
    title = 'Calm the rear', signal = 'Rear tyres sliding',
    why = 'A quick pedal change can shift grip away from the rear.',
    experiment = 'Make the transition from brake to throttle more gradual.',
    check = 'On two passes, feel for a stable rear as you add power.',
  },
  understeer = {
    title = 'Give the front grip', signal = 'Front tyres sliding',
    why = 'Front tyres share their grip between braking and turning.',
    experiment = 'Try braking one car length earlier before the turn.',
    check = 'Can you reach the inside twice without adding more lock?',
  },
  wheelspin = {
    title = 'Feed in the power', signal = 'Wheelspin detected',
    why = 'Opening the steering frees up grip for acceleration.',
    experiment = 'Squeeze the throttle as you unwind the wheel.',
    check = 'Try two exits with one smooth squeeze and no wheelspin.',
  },
  abs = {
    title = 'Feel the brake pedal', signal = 'Sustained ABS activity',
    why = 'ABS limits wheel slip. A brief pulse can be normal.',
    experiment = 'Try easing off the brake a little as speed drops.',
    check = 'Does ABS pulse less while you still make the turn?',
  },
  sawing = {
    title = 'Quiet the wheel', signal = 'Repeated steering reversals',
    why = 'Looking further ahead can reduce last-second corrections.',
    experiment = 'Move your gaze to the exit before you reach the apex.',
    check = 'Count corrections on two passes. Can you use one fewer?',
  },
  coast = {
    title = 'Find the pause', signal = 'Long coast detected',
    why = 'A pause between pedals can help rotation or cost time.',
    experiment = 'Pick a visible exit marker for starting your throttle.',
    check = 'Can you use that mark twice without lifting again?',
  },
}

function Incidents.new()
  return setmetatable({ turns = {} }, Incidents)
end

-- Keep only five lap stamps per signal. The detector reuses its event array.
function Incidents:record(k, ids, lapNumber, inTraffic)
  if inTraffic or not k or k < 1 or lapNumber < 1 then return end
  for _, id in ipairs(ids) do
    if cards[id] then
      local turn = self.turns[k] or { all = {} }
      self.turns[k] = turn
      local seen = turn[id] or {}
      turn[id] = seen
      local slot = lapNumber % WINDOW
      seen[slot], turn.all[slot] = lapNumber, lapNumber
    end
  end
end

local function occurrences(seen, lap, numbers)
  local count, last = 0, 0
  for i = math.max(1, lap - WINDOW + 1), lap do
    if seen[i % WINDOW] == i then
      count, last = count + 1, i
      if numbers then numbers[count] = tostring(i) end
    end
  end
  return count, last
end

-- Address control before refinement. Within each group, favour recurring
-- signals, then the detector's priority. Break ties consistently across turns.
local refinement = { abs = true, sawing = true, coast = true }
local function prefer(best, id, n, rank, last, index)
  if not best.id then return true end
  if refinement[id] ~= refinement[best.id] then return not refinement[id] end
  if n ~= best.count then return n > best.count end
  if rank ~= best.rank then return rank < best.rank end
  if last ~= best.last then return last > best.last end
  return index < best.k
end

function Incidents:review(k, currentLapNumber)
  local best = {}
  for index, turn in pairs(self.turns) do
    if not k or k == index then
      for rank, id in ipairs(Mistakes.PRIORITY) do
        if turn[id] then
          local n, last = occurrences(turn[id], currentLapNumber)
          if n > 0 and prefer(best, id, n, rank, last, index) then
            best.id, best.k, best.rank, best.count, best.last = id, index, rank, n, last
          end
        end
      end
    end
  end
  if not best.id then return nil end

  local turn, card, laps = self.turns[best.k], cards[best.id], {}
  occurrences(turn[best.id], currentLapNumber, laps)
  return {
    id = best.id, k = best.k, incident = true, improved = false, title = card.title,
    observed = card.signal .. (best.count == 1 and ' on lap ' or ' on laps ') .. table.concat(laps, ', ') .. '.',
    why = card.why, experiment = card.experiment, check = card.check,
    -- Denominator counts only laps with recorded incidents at this turn.
    count = best.count, total = occurrences(turn.all, currentLapNumber),
  }
end

function Incidents.reminder(id)
  local card = cards[id]
  if card then return card.title, card.check end
end

return Incidents
