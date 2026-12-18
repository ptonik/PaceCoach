-- Pit conversation. Route a small set of questions locally and ground each
-- reply in an observation, an uncertainty where needed and one next run.
-- No calls to the game, network or filesystem. Asking never changes a setting.
local U = require('src/util')
local Learning = require('src/learning')
local Names = require('src/circuit_names')
local E = {}

local function number(n)
  return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

local function intent(q)
  if q:find('trail brak') or q:find('trailbrak') or q:find('brake release') or q:find('releasing the brake') then return 'trail' end
  if q:find('fastest') or q:find('best lap') or q:find('personal best') or q:find(' pb ') then return 'best' end
  if q:find('habit') or q:find('pattern') or q:find('keep doing') or q:find('driver notice') or q:find('coach notice')
      or q:find('weakness') or q:find('mistake') then return 'habits' end
  if q:find('without') or q:find('ready') or q:find('solo') or q:find('turn off') or q:find('racing line')
      or q:find('improving') or q:find('on my own') or q:find('quieter') then return 'solo' end
  if q:find('practi') or q:find('drill') or q:find('school') or q:find('next') or q:find('exercise') then return 'drill' end
  if q:find('slower') or q:find(' slow ') or q:find('corner') or q:find('losing time') or q:find('lost time') or q:find('brak')
      or q:find('throttle') or q:find('turn ') or q:find('focus') or q:find('here') or q == ' why ' then return 'turn' end
end

local function clean(lap)
  return lap.quality == 'clean' and lap.valid ~= false and number(lap.timeMs) and lap.timeMs > 0
end

local function pass(lap, k)
  local p = lap.turns and lap.turns[k]
  if p and p.valid ~= false and not p.traffic and not p.drill and p.id ~= 'offTrack'
      and p.detail and not p.detail.offTrack then return p end
end

local function say(title, evidence, experiment, tab, k)
  return { title = title, evidence = evidence, experiment = experiment, tab = tab, k = k }
end

local function samePlan(a, b)
  if not a.help or a.help == 'unknown' or a.help ~= b.help then return false end
  if a.varied or b.varied then
    if not a.plan or not b.plan or #a.plan ~= #b.plan then return false end
    for i, level in ipairs(a.plan) do if b.plan[i] ~= level then return false end end
  end
  return true
end

-- Compare the fastest clean, clear lap in the session buffer to its closest
-- preceding peer under the same assistance. Never splice in a teacher split.
local function bestLap(app, k, mph)
  local laps, best, peer = app.laps or {}
  for i, lap in ipairs(laps) do
    if clean(lap) and (not best or lap.timeMs < laps[best].timeMs) then best = i end
  end
  if not best then
    return say('No clear lap yet', 'I need clean laps without traffic to compare what changed.',
      'Give me two laps with the same coaching level, setup and tyres.', 'Progress')
  end
  local quick = laps[best]
  local title = string.format('Lap %d   /   %s', quick.number or best, U.formatLap(quick.timeMs))
  local shared
  for i, lap in ipairs(laps) do
    if i ~= best and clean(lap) and (quick.conditions and quick.conditions.key) == (lap.conditions and lap.conditions.key) then
      if samePlan(quick, lap) then
        if i > best then
          peer = peer or i
          break
        end
        peer = i
      elseif quick.plan and lap.plan and (i < best or not shared) then
        -- During a fade every lap can have a different mix of help. A
        -- matched turn is still useful, but a whole-lap comparison is not.
        for j in ipairs(quick.plan) do
          if (not k or j == k) and quick.plan[j] == lap.plan[j] and pass(quick,j) and pass(lap,j) then
            shared = i
            break
          end
        end
      end
    end
  end
  local partial = not peer
  peer = peer or shared
  if not peer then
    return say(title, 'That was your quickest clear lap in recent history. I need another with similar conditions and the same coaching.',
      'Repeat it on a clear track with the same settings.', 'Progress')
  end
  local other = laps[peer]
  local difference = other.timeMs - quick.timeMs
  local fact = partial and 'Help varied across these laps. I compared only turns with the same cues on lap '
    .. (other.number or peer) .. '.' or string.format('Your quickest clear lap here was %s lap %d with the same help.',
    difference < .5 and 'level with' or string.format('%.3f s faster than', difference / 1000), other.number or peer)
  local turn, gain, detail, prior
  for i in ipairs(app.track and app.track.corners or {}) do
    local x, y = pass(quick, i), pass(other, i)
    if (not k or i == k) and x and y and number(x.segmentMs) and number(y.segmentMs)
        and x.segmentMs > 0 and y.segmentMs > 0 and x.detail.context == y.detail.context
        and (x.help or (quick.plan or {})[i] or quick.help) == (y.help or (other.plan or {})[i] or other.help) then
      local delta = y.segmentMs - x.segmentMs
      if not gain or delta > gain then turn, gain, detail, prior = i, delta, x.detail, y.detail end
    end
  end
  if not turn then
    return say(title, fact .. ' I lack matching corner data for those laps.',
      'Check both passes in the replay before changing your technique.', 'Progress')
  end
  local sign = gain > 0 and 'quicker' or 'slower'
  local split = math.abs(gain) < 5 and 'within 0.01 s' or string.format('%.2f s %s', math.abs(gain)/1000, sign)
  fact = fact .. string.format(' The T%d segment was %s.', turn, split)
  if number(detail.exitKmh) and number(prior.exitKmh) then
    local f = mph and .621371 or 1
    fact = fact .. string.format(' Exit speed was %.1f vs %.1f %s.', detail.exitKmh*f, prior.exitKmh*f, mph and 'mph' or 'km/h')
  end
  local verify = 'One pair cannot tell me why. Hold the entry speed steady and compare two more exits.'
  if number(detail.brakeRelM) and number(prior.brakeRelM) and not detail.brakeClipped and not prior.brakeClipped then
    local shift = U.round(detail.brakeRelM - prior.brakeRelM)
    if math.abs(shift) >= 2 then
      fact = fact .. string.format(' You braked %d m %s.', math.abs(shift), shift > 0 and 'later' or 'earlier')
    end
  end
  return say(title, fact, verify, 'Learn', turn)
end

local function solo(app)
  local s = app.support and app.support.stats or {}
  if not s.soloMs then
    local worst = app.fade and app.fade.worst
    local help = worst and (' Start with a quiet test at T' .. worst .. ' when it feels repeatable.')
      or ' Try a short check before deciding to leave the line off.'
    return say('Try a quiet lap', 'You have ' .. (s.soloN or 0) .. ' clean Solo laps.' .. help,
      'Pick a fixed trackside marker. Record three clear Solo laps on the same setup, then check the spread.', 'Progress')
  end
  local text = 'Your last three clean Solo laps have a median of ' .. U.formatLap(s.soloMs) .. '.'
  if s.previousMs then
    local d = s.soloMs - s.previousMs
    text = text .. (math.abs(d) <= s.previousMs * .001 and ' That held steady against the previous three.'
      or string.format(' That is %.3f s %s than the previous three.', math.abs(d)/1000, d < 0 and 'faster' or 'slower'))
  else
    text = text .. ' Six clear Solo laps will give us two groups to compare.'
  end
  if s.attempts and s.attempts > 0 then
    text = text .. string.format(' %d of your last %d Solo attempts were clean.', s.clean, s.attempts)
  end
  if number(s.spreadMs) then text = text .. string.format(' Spread %.3f s.', s.spreadMs / 1000) end
  local nextRun = s.attempts and s.clean and s.clean < s.attempts
    and 'Keep a little margin at the exit. Aim for two clean laps in a row before chasing time.'
    or 'Try three more Solo laps next session before asking for help. Keep tyres, fuel and assists similar.'
  return say('Without the line', text, nextRun, 'Progress')
end

local function review(app, k)
  local list = {}
  for _, lap in ipairs(app.laps or {}) do
    local p = clean(lap) and pass(lap, k)
    if p then
      local last = list[#list]
      if last and (p.help ~= last.help or p.detail.context ~= last.detail.context) then list = {} end
      list[#list + 1] = p
    end
  end
  local latest = list[#list]
  if latest and app.referenceNumber and latest.reference and latest.reference ~= app.referenceNumber then
    return say('T' .. k .. '   /   New reference', 'Your last clear pass used an earlier reference.',
      'Keep the same marker for another clean pass before judging the gap.', 'Learn', k)
  end
  local r = Learning.review(list, app.settings and app.settings.mph)
  if not r and app.incidents then r = app.incidents:review(k, (app.lapNumber or 0) + 1) end
  if not r then
    return say('T' .. k .. '   /   Start here', 'I need a clear, measured pass before I can explain a loss here.',
      'Pick a landmark near turn-in. Make two clean passes and compare exit speeds.', 'Learn', k)
  end
  local f = app.lesson and app.lesson.focus
  if f and f.k == k and (f.streak or 0) > 0 and app.focusText and not r.incident then
    return say('T' .. k .. '   /   Confirm it', r.observed, app.focusText(f) .. ' Check that your exit holds up.', 'Learn', k)
  end
  return say('T' .. k .. '   /   ' .. r.title, r.observed .. ' ' .. r.why, r.experiment .. ' ' .. r.check, 'Learn', k)
end

function E.ask(app, question, previous)
  question = tostring(question or ''):sub(1, 180):gsub('%c', ' '):match('^%s*(.-)%s*$')
  local q = (' ' .. question:lower():gsub('[^%w]+', ' ') .. ' '):gsub(' +', ' ')
  local explicit = tonumber(q:match(' t%s*(%d+) ') or q:match(' turn (%d+) ') or q:match(' corner (%d+) '))
  if not explicit then
    local named,matches = Names.find(app.track,question)
    if matches then
      local turns={}
      for _,j in ipairs(matches) do turns[#turns+1]='T'..j end
      local answer=say('Which part?', 'That name covers '..table.concat(turns,', ')..'.',
        'Ask again with a T number for the precise split.', 'Track')
      answer.question,answer.topic=question,'turn'
      return answer
    end
    explicit=named
  end
  local topic = intent(q)
  if previous and previous.topic == 'best' and explicit and (q:match('^ what about ') or q:match('^ and ')) then
    topic = 'best'
  end
  topic = topic or (explicit and 'turn') or 'help'
  local focus = app.lesson and app.lesson.focus
  local split = app.support and app.support.split
  local k = explicit or (previous and previous.k) or (focus and focus.k) or (app.fade and app.fade.worst) or (split and split.k) or 1
  local corners = app.track and app.track.corners or {}
  local result
  if (explicit and not corners[explicit]) or (topic == 'turn' and #corners == 0) then
    result = say('Check the turn', #corners == 0 and 'I have no corner map yet.' or 'I can see turns 1 to ' .. #corners .. ' on this layout.',
      'Choose a turn from the map and ask again.', 'Track')
  elseif topic == 'best' then
    result = bestLap(app, explicit, app.settings and app.settings.mph)
  elseif topic == 'solo' then
    result = solo(app)
  elseif topic == 'habits' then
    local p = app.profile
    local pattern = p and (p.pattern and p:pattern() or p.summary and p:summary(app))
    local skill = p and p.skills and p.skills[p.strongest]
    local drill = skill and ({
      brakeDiffM = 'Keep one board in view. Repeat the same brake point twice and compare the exits.',
      releaseDiffM = 'Keep your marker fixed and taper the brake. Check whether the car turns more smoothly.',
      wideM = 'Pick a mark on the inside kerb. Can you reach it twice at your usual speed?',
      throttleDiffM = 'As the wheel unwinds, aim for a single squeeze you can hold to the exit.',
      reversalDiff = 'Look through the turn. Compare steering corrections on two passes at similar speed.',
      exitDiffKmh = 'Repeat the entry, open the steering earlier and compare both exits.',
    })[skill.field]
    result = say('What keeps coming back?', pattern or 'I need more measured passes to separate a pattern from a one-off.',
      drill or 'Pick one corner and repeat the entry twice. Compare the exit speed each time.', 'Driver')
  elseif topic == 'trail' then
    local fact = 'Ease off the brake as you add steering. The front tyres share their grip between slowing and turning.'
    for i = #(app.laps or {}), 1, -1 do
      local lap = app.laps[i]
      local p = clean(lap) and pass(lap, k)
      local d = p and p.detail
      if d and number(d.brakeEndRelM) and number(d.peakBrake) and d.peakBrake > 0 then
        local m = U.round(d.brakeEndRelM)
        local pos = m == 0 and 'at' or (math.abs(m) .. (m > 0 and ' m after' or ' m before'))
        fact = fact .. string.format(' On lap %d you came off the brake %s the mapped start of T%d.', lap.number or i, pos, k)
        break
      end
    end
    result = say('Trail braking', fact,
      'In the sim, spend two minutes on your usual marker, five easing off more gradually, then three without cues. Compare the line and exit speed.', 'School')
  elseif topic == 'drill' and previous and previous.topic == 'trail' then
    result = say('Check the release', 'Keep the same turn-in marker and approach speed. Does the car settle when you ease off?',
      'Try two gradual releases. Compare your minimum speed and exit, then repeat without help.', 'School')
  elseif topic == 'drill' then
    local task = app.school and app.school.summary and app.school:summary(app)
    if (explicit or previous and previous.k) and corners[k] then
      result = review(app, k)
      result.evidence = 'Start with one change. Keep the rest of the approach as repeatable as you can.'
    else
      result = say('One thing to practise', task or 'Start with a turn you can recognise early.',
        'Mark where you brake. Try to repeat that point twice, then compare the time through the exit.', 'School')
    end
  elseif topic == 'turn' and corners[k] then
    result = review(app, k)
  else
    result = say('What should we look at?', 'I can read your recorded laps and explain a practice drill.',
      'Try "Why am I slow at T2?" or choose a question below.')
  end
  if topic == 'trail' and result.tab == 'School' then result.chapter = 5 end
  if result.k and corners[result.k] and corners[result.k].nickname then
    local t=corners[result.k]
    result.title = result.title:gsub('^T'..result.k..' ',function() return t.name..' ' end)
    if not result.title:find(t.nickname,1,true) then result.title = result.title..'   /   '..t.nickname end
  end
  result.question, result.topic = question, topic
  return result
end

return E
