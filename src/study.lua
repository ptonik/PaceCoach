-- Select one lesson for the pits and the written debrief. The two sources
-- answer different questions. Car sensors can identify an incident on lap
-- one. A timing comparison needs a reference and matching split lengths.
local Learning = require('src/learning')
local Incidents = require('src/incidents')
local S = require('src/strings')
local Study = {}

function Study.lap(app)
  local pending = app.pendingLap and app.pendingLap.lap.complete
  return app.lapNumber + (pending and 2 or 1)
end

function Study.suggest(app)
  local f = app.settings.lessons and app.lesson and app.lesson.focus
  if f then return f.k end
  local signal = app.incidents and app.incidents:review(nil, Study.lap(app))
  if signal then return signal.k end
  local rows = app.lesson and app.lesson:ranking()
  return rows and rows[1] and rows[1].k or 1
end

function Study.review(app, k, source)
  local corner = app.track and app.track.corners[k]
  if not corner then return end
  local signal = app.incidents and app.incidents:review(k, Study.lap(app))
  local hist = app.lesson and app.lesson.corners[k]
  local recent = hist and hist.passes
  local data = Learning.review(recent, app.settings.mph)
  if data then
    data.k = k
    local last = recent[#recent]
    data.split = last.drill and 'corner repeat' or 'full segment'
    data.reference = last.reference == app.referenceNumber and (S.benchmark[app.coachLabel] or 'benchmark')
      or 'earlier reference'
    -- Once a driver reaches the exercise target, reinforce the precise
    -- marker they just used, even if a small gap to the teacher remains.
    local f = app.lesson.focus
    if f and f.k == k and f.streak > 0 and last.reference == app.referenceNumber then
      data.confirm = true
      data.experiment = app.focusText(f)
      data.check = 'Can you repeat that pass and hold the exit speed?'
      if not data.improved and (data.id == 'brakeEarly' or data.id == 'brakeLate') then
        data.title = 'Hold the marker'
        if not data.evidence or data.evidence.verified then
          data.why = 'You hit the practice target. Repeating it tells you more than moving the marker again.'
        end
      end
    end
  end
  local useSignal = signal and (source == 'incident' or not data or
    (not source and not data.improved and (signal.count >= 2 or data.id == 'ok' or data.id == 'gain')))
  local picked = useSignal and signal or data
  if picked then picked.name = corner.name end
  return picked, signal ~= nil and data ~= nil
end

-- Store a topic only, never a braking distance or a target from the old
-- benchmark. The next session opens with a question, not stale advice.
function Study.remember(entry, app, card)
  if not card or not (card.improved or card.count >= 2) then return end
  if card.id == 'ok' or card.id == 'gain' or card.id == 'slower' then return end
  local c = app.track.corners[card.k]
  local last = app.cornerResults and app.cornerResults[card.k]
  local data = last and last.detail
  local missing = data and (data.brakeClipped or data.refBrakeClipped)
  local brake = card.id == 'brakeEarly' or card.id == 'brakeLate'
  entry.lessonId = brake and missing and 'checkMarker' or card.id
  entry.lessonTurn, entry.lessonApex, entry.lessonGrid = card.k, c.apexCell, app.track.n
  entry.lessonSide, entry.lessonSignal = c.dir == 'left' and -1 or 1, card.incident and 1 or 0
end

function Study.previous(app)
  local history = app.history
  if not history or not app.track then return end
  local entry = history[#history]
  if entry and entry == app.session then entry = history[#history - 1] end
  if not entry or not entry.lessonId or entry.lessonGrid ~= app.track.n then return end
  local c = app.track.corners[entry.lessonTurn]
  if not c or c.apexCell ~= entry.lessonApex or (c.dir == 'left' and -1 or 1) ~= entry.lessonSide then return end
  local source = entry.lessonSignal == 1 and Incidents or Learning
  local title, question = source.reminder(entry.lessonId)
  if title then return { k = c.index, name = c.name, title = title, question = question } end
end

return Study
