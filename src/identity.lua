-- Describe repeatable behaviour from the driver's local notebook. A profile
-- row is already a clean lap, with clipped and unobserved values left out.
-- No extra copy of the lap or permanent rating is stored.
local Profile = require('src/profile')
local Identity = {}
Identity.__index = Identity
local fmt = string.format
local KEEP = 12

-- Match the signs in Coach.detail. The two one-sided windows only count
-- excess steering corrections and slower exits as outside the target.
local language = {
  { 'Brake points hold up', 'braked early', 'braked late' },
  { 'You time the release well', 'released early', 'released late' },
  { 'Your line holds up', 'ran wider', 'ran tighter' },
  { 'Throttle timing holds up', 'picked up power late', 'picked up power early' },
  { 'You keep the wheel quiet', 'made extra corrections' },
  { 'Exit speed holds up', 'left the turn slower' },
}

local function collect(app, p)
  local corners = app.track and app.track.corners or {}
  local rows, n, solo, quiet, guided = {}, 0, 0, 0, false
  for i = #p.rows, 1, -1 do
    local r = p.rows[i]
    if r.track == p.track and r.car == p.car and r.grid == p.grid then
      n = n + 1
      if #rows < KEEP then rows[#rows+1] = r end
      if r.help == 'solo' then
        solo = solo + 1
        for k,t in pairs(r.turns) do
          if corners[k] and corners[k].apexCell == t.apex then quiet = quiet + 1 end
        end
      elseif r.help == 'guided' and solo > 0 then guided = true end
    end
  end
  local info = { laps = #rows, saved = n, solo = solo, quiet = quiet, skills = {} }
  if solo >= 3 then
    if quiet > 0 then
      info.milestone = fmt('%d measured turns on %d clean Solo laps here.',quiet,solo)
    else
      info.milestone = fmt('%d clean Solo laps here.',solo)
    end
    if guided then info.milestone = 'From Guided to Solo. ' .. info.milestone end
  elseif solo > 0 then
    info.milestone = fmt('%d of 3 clean Solo laps here. Three set your first median.',solo)
  end

  -- A strength needs evidence across turns and laps. A recurring difference
  -- needs the same direction at the same turn on at least three laps.
  local best, spot, score = nil, nil, 0
  for i,skill in ipairs(Profile.skills) do
    local total = {i=i, n=0, hit=0, seen={}, laps=0, bends=0, score=0}
    info.skills[i] = total
    for k,c in ipairs(corners) do
      local count, low, high, values = 0, 0, 0, {}
      for ix = #rows, 1, -1 do
        local t = rows[ix].turns[k]
        local value = t and t.apex == c.apexCell and t[i]
        if value then
          count = count+1
          if not total.seen[ix] then total.laps, total.seen[ix] = total.laps+1, true end
          local side = value > skill.tolerance and 1
            or (not skill.oneWay and value < -skill.tolerance and -1 or 0)
          if side == 1 then high = high+1 elseif side == -1 then low = low+1 end
          values[#values+1] = side
        end
      end
      if count > 0 then total.bends = total.bends + 1 end
      total.n, total.hit = total.n + count, total.hit + count - high - low
      local repeated = math.max(high,low)
      local dir = high > low and 1 or -1
      -- Retire a stale pattern after two measured attempts without it.
      if repeated >= 3 and repeated/count >= .6 and (values[count] == dir or values[count-1] == dir)
          and repeated - (count-repeated)*.5 > total.score then
        total.score = repeated - (count-repeated)*.5
        total.spot = {i=i, k=k, n=count, repeated=repeated, side=dir, values=values,
          text=fmt('You %s on %d of %d passes.',language[i][dir == 1 and 2 or 3],repeated,count)}
      end
    end
    if total.score > score then score,spot = total.score,total.spot end
    total.reliable = total.laps >= 3 and total.bends >= 2 and total.n >= 6 and total.hit/total.n >= .8
    if total.reliable and not total.spot and (not best or total.hit/total.n > best.hit/best.n
          or (total.hit/total.n == best.hit/best.n and total.n > best.n)) then best = total end
  end
  info.strength, info.spot = best, spot
  if best then
    info.title = language[best.i][1]
    info.proof = fmt('%d of %d passes in range across %d turns.',best.hit,best.n,best.bends)
  elseif info.laps < 3 then
    info.title = 'Finding your rhythm'
    info.proof = fmt('Finish %d more clean %s to start finding habits.',3-info.laps,
      info.laps == 2 and 'lap' or 'laps')
  else
    info.title = spot and 'A pattern to explore' or 'Keep looking for a pattern'
    info.proof = 'A strength needs repeatable results at several turns.'
  end
  return info
end

function Identity.new(app)
  return setmetatable({ session=app.profile and app.profile.session, radio={} }, Identity)
end

local function median(t)
  local a,b,c = t[1],t[2],t[3]
  return a+b+c - math.min(a,b,c) - math.max(a,b,c)
end

-- Compare the amount of radio actually played, including spotter calls.
-- Voice settings and coaching level affect it. Never call it a skill gain.
function Identity:finish(app, lap)
  local p = app.profile
  if not p or app.playbackHelp or lap.identityDone then return end
  if self.session ~= p.session then self.session,self.radio = p.session,{} end
  lap.identityDone = true
  if lap.quality ~= 'clean' or lap.mixed or lap.traffic or not lap.valid or not lap.complete
      or lap.help == 'memory' then return end
  local r = self.radio
  local calls = lap.calls or 0
  if #r < 3 then r[#r+1] = calls return end
  r.recent = r.recent or {}
  local latest = r.recent
  latest[#latest+1] = calls
  if #latest > 3 then table.remove(latest,1) end
  if #latest == 3 then
    local first, now = median(r),median(latest)
    r.text = first == now and fmt('Radio this session    Steady at %d clips per lap',now)
      or fmt('Radio this session    %d to %d clips per lap', first, now)
  end
end

-- Cache the analysis between laps. New profile sessions can start on
-- the same app instance before there is a new row.
function Identity:view(app)
  local p = app.profile
  if not p then return end
  local row = p.rows[#p.rows]
  if not self.info or self.track ~= app.track or self.row ~= row or self.profile ~= p then
    self.info = collect(app,p)
    self.track,self.row,self.profile = app.track,row,p
  end
  local v = self.info
  local d = app.diagnosis and app.diagnosis.stats
  v.read = nil
  if d and d.attempts > 0 then
    v.read = fmt('Self-review    %d/%d correct',d.correct,d.attempts)
    if d.solo > 0 then v.read = v.read .. fmt('    Solo %d/%d',d.soloCorrect,d.solo) end
  end
  v.radio = self.session == p.session and self.radio.text or nil
  return v
end

function Identity:summary(app)
  local v = self:view(app)
  if not v then return 'Waiting for driver data.' end
  local span = v.laps == 0 and 'First drive.' or fmt('Last %d clean %s here.',v.laps,v.laps==1 and 'lap' or 'laps')
  local t = { span, v.title .. '.', v.proof }
  if v.spot then t[#t+1] = fmt('T%d. %s',v.spot.k,v.spot.text) end
  if v.milestone then t[#t+1] = v.milestone end
  if v.read then t[#t+1] = v.read .. ' across all combinations.' end
  if v.radio then t[#t+1] = v.radio .. ' (first and latest three clean practice laps, medians).' end
  return table.concat(t,' ')
end

return Identity
