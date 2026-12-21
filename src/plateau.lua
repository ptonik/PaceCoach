-- An invitation, never an unsolicited return of the radio. Keep the two
-- coached attempts out of Solo results and freeze the comparison before
-- practice. A run is local to this stint and needs no file or network.
local U, Evidence = require('src/util'), require('src/evidence')
local cfg = require('src/config')
local Plateau = {}
Plateau.__index = Plateau
local fmt = string.format

-- These are experiments, not assertions about why a driver is slower.
-- Look for the same measured difference on at least 7 of the 10 passes.
local skills = {
  { id='noTrail', field='releaseDiffM', threshold=cfg.coach.trailShortM, title='Brake release',
    fact='released the brake %.0f m sooner', cue='Keep the marker. Taper the pressure as you turn.' },
  { id='gasLift', field='liftsDiff', threshold=1, title='One squeeze',
    fact='lifted again on exit', cue='Wait for a line that lets you add power in one squeeze.' },
  { id='coast', field='coastDiffM', threshold=cfg.coach.coastM, title='Coasting',
    fact='coasted %.0f m farther', cue='Keep the entry speed. Shorten the pause between pedals.' },
  { id='throttleLate', field='throttleDiffM', threshold=math.max(5,cfg.coach.throttleLateM*.75), title='Throttle timing',
    fact='picked up the throttle %.0f m later', cue='Keep the entry speed. Start the squeeze a little earlier as you unwind.' },
  { id='busyHands', field='reversalDiff', threshold=cfg.coach.busyHandsExtra, title='Steering corrections',
    fact='made %.0f extra corrections', cue='Keep the entry speed. Try one turn in and one unwind.' },
  { id='wide', field='wideM', threshold=cfg.coach.lineM, title='Apex placement',
    fact='ran %.1f m wider', cue='Hold the entry speed. Aim closer to the inside kerb.' },
  { id='brakeLate', field='brakeDiffM', sign=-1, threshold=cfg.coach.brakeLateM, title='Earlier braking',
    fact='started braking %.0f m later', cue='Try a slightly earlier marker. Watch your exit speed.' },
  { id='brakeEarly', field='brakeDiffM', threshold=cfg.coach.brakeEarlyM, title='Brake marker',
    fact='started braking %.0f m sooner', cue='Move the marker a small step later. Keep the same line.' },
  -- If the target pedals were inferred, use the driver's own telemetry.
  -- These are opportunities to experiment even when the lift was deliberate.
  { id='coast', own='coastDiffM', field='coastM', threshold=cfg.coach.coastM, title='Coasting',
    fact='coasted for %.0f m', cue='Hold the entry speed. Try a shorter pause between pedals.' },
  { id='gasLift', own='liftsDiff', field='lifts', threshold=1, title='One squeeze',
    fact='lifted again on exit', cue='Wait for a line that lets you add power in one squeeze.' },
}

local function finite(n)
  return type(n)=='number' and n==n and math.abs(n)<1e9
end

local function median(rows, key, first, last)
  local values = {}
  for i=first or 1,last or #rows do values[#values+1] = rows[i][key] end
  table.sort(values)
  return values[(#values+1)/2]
end

local function sample(pass,skill)
  if not pass or not pass.valid or pass.mixed or pass.traffic or pass.drill or pass.id=='offTrack'
      or not pass.reference or not finite(pass.lossMs) or not finite(pass.exitMs)
      or not finite(pass.segmentMs) or pass.segmentMs <= 0 then return end
  local d = pass.detail
  if not d or d.measured == false or d.offTrack or not finite(d.exitKmh) or d.exitKmh <= 0
      or not finite(d.approachKmh) or d.approachKmh <= 0 or not finite(d[skill.field]) then return end
  if skill.id=='noTrail' and (not finite(d.brakeEndRelM)
      or d.brakeEndRelM+d.releaseDiffM < cfg.coach.trailMinM) then return end
  if skill.field == 'brakeDiffM' and (d.brakeClipped or d.refBrakeClipped) then return end
  return d[skill.field] * (skill.sign or 1)
end

-- Keep the same trackside approach point and the same benchmark. The
-- segment crossing the timing line belongs to two laps and is omitted.
local function candidate(rows,k,skill)
  local hits, passes = 0, {}
  local latest = rows[10].turns[k]
  if not sample(latest,skill) then return end
  for i,row in ipairs(rows) do
    local pass = row.turns[k]
    local value = sample(pass,skill)
    if value and Evidence.matches(latest,pass) then
      if value >= skill.threshold then hits=hits+1 end
      passes[#passes+1]={gap=pass.lossMs,value=value}
    elseif i>7 then return end
  end
  if hits < 7 or #passes < 9 then return end
  -- With a single missing sample, use the lower middle of the remaining
  -- values. Keep all ten for the hit count and the lap-level comparison.
  table.sort(passes,function(a,b) return a.gap<b.gap end)
  local gap = passes[5].gap
  if gap < 50 then return end
  table.sort(passes,function(a,b) return a.value<b.value end)
  local value = passes[5].value
  return { k=k, id=skill.id, title=skill.title, cue=skill.cue, value=value,
    fact=fmt(skill.fact,value), hits=hits, gap=gap, ref=latest, skill=skill,
    score=gap*hits, base={} }
end

-- The coarse context key catches setup or tyre changes. Within one band
-- still reject a material difference using the Driver check tolerances.
local limits={fuel=5,tyreTemp=10,wear=.05,roadTemp=5,wet=.05,grip=.02}
local function comparable(a,b)
  for key,limit in pairs(limits) do
    local x,y=a[key],b[key]
    if x~=y and (not finite(x) or not finite(y) or math.abs(x-y)>limit) then return false end
  end
  return a.compound==b.compound and a.setup==b.setup and a.assists==b.assists
end

local function derivedPedals(app)
  local r=app.coachPlan and app.coachPlan.lap
  return app.teacherDerived and app.coachLabel=='teacher'
    or app.coachLabel=='limit' or app.coachLabel=='estimate'
    or (r and (r.pedals=='derived' or r.estimated or r.source=='limit' or r.source=='estimate'
      or (r.source=='ai' and r.pedals~='measured')))
end

local function offerFor(app,rows)
  for i=1,9 do
    if not comparable(rows[i].conditions,rows[10].conditions) then return end
  end
  local first,last = median(rows,'ms',1,5),median(rows,'ms',6,10)
  if math.abs(last-first) > first*.001 then return end
  -- A late breakthrough might not yet shift the five-lap median.
  if median(rows,'ms',8,10) < first*.999 then return end
  local best
  local derived=derivedPedals(app)
  for k in ipairs(app.track.corners) do
    for _,skill in ipairs(skills) do
      local allowed = derived and (skill.own or skill.id=='wide' or skill.id=='busyHands')
        or not derived and not skill.own
      local item = allowed and candidate(rows,k,skill)
      if item and (not best or item.score > best.score) then best = item end
    end
  end
  if not best then return end
  best.early,best.late,best.context,best.track=first,last,rows[10].context,app.track
  best.conditions=rows[10].conditions
  best.model=app.coachLabel=='limit' or app.coachLabel=='estimate'
  if rows[10].mode=='solo' then
    for i=8,10 do
      local pass=rows[i].turns[best.k]
      if pass.help~='solo' then return end
      best.base[#best.base+1]={ms=rows[i].ms,pass=pass,segment=pass.segmentMs}
    end
  end
  return best
end

local function other(app)
  return (app.racecraft and app.racecraft.active) or (app.challenges and app.challenges.shot) or app.playbackHelp or app.recall or (app.profile and app.profile.active)
    or (app.school and app.school.active) or (app.settings and app.settings.repeatCorner)
end

local function clean(lap)
  return lap.complete and lap.valid and lap.quality=='clean' and not lap.mixed and not lap.traffic
    and not lap.requested and not lap.invalid and finite(lap.timeMs) and lap.timeMs>0 and lap.turns
end

local function context(lap)
  local c=lap.conditions
  return c and type(c.key)=='string' and c.key~='' and c.key or nil
end

function Plateau.new()
  return setmetatable({rows={}},Plateau)
end

function Plateau:reset()
  self.rows,self.active,self.offer,self.last,self.note={},nil,nil,nil,nil
end

function Plateau:accept(app)
  local o=self.offer
  if not o or self.active or other(app) or app.pendingLap or (app.car.speedKmh or 0)>5
      or not app.fade or app.track~=o.track or app.settings.lessons==false then return false end
  -- A Guided or Adaptive plateau still needs its own three Solo laps
  -- before the refresher. Never compare the three checks with guided pace.
  local warmup = #o.base==3 and 0 or 3
  self.active={o=o, warmup=warmup, n=0, finished=0, after={}, choice=app.support.choice}
  self.offer,self.last,self.note,self.rows=nil,nil,nil,{}
  return true
end

function Plateau:decline()
  self.offer,self.rows=nil,{}
end

function Plateau:cancel(app,note)
  if not self.active then return end
  local lap=app.recorder and app.recorder.lap
  if lap and lap.plateau and not lap.complete then
    -- A late rejection can arrive just after the following lap starts.
    -- Do not score a partial plan. Keep it quiet until the next crossing.
    lap.mixed,lap.plateauFocus=true,nil
    for k in ipairs(lap.turnPlan or {}) do lap.turnPlan[k]='solo' end
  end
  self.active,self.rows=nil,{}
  self.note=note or 'Stopped. Your usual mode resumes at the line.'
end

-- The game reports validity a little after the timing line. Plan by
-- starts, grade by finishes. The user's chosen mode is never overwritten.
function Plateau:plan(app,lap)
  local a=self.active
  if not a or lap.plateau then return end
  if other(app) or app.track~=a.o.track or app.support.choice~=a.choice or app.settings.lessons==false then
    self:cancel(app,'Practice settings changed. The check stopped.')
    return
  end
  if a.current and not a.current.complete then
    self:cancel(app,'A partial lap interrupted the check.')
    return
  end
  local index=a.n+1
  if index>a.warmup+5 then return end
  if context(lap)~=a.o.context or not comparable(lap.conditions,a.o.conditions)
      or (app.referenceNumber and app.referenceNumber~=a.o.ref.reference) then
    self:cancel(app,'Conditions or the reference changed. No comparison this time.')
    return
  end
  local phase=index-a.warmup
  local coach=phase==1 or phase==2
  local k=a.o.k
  a.n,a.current=index,lap
  lap.plateau=index
  lap.adaptive=false
  lap.help=coach and 'adaptive' or 'solo'
  app.support.mode=lap.help
  local map=string.rep('S',#app.track.corners)
  if coach then
    map=map:sub(1,k-1)..'G'..map:sub(k+1)
    lap.plateauFocus={k=k,id=a.o.id,value=a.o.value,streak=0,plateau=true,attempt=phase}
  end
  app.fade:plan(lap,map)
end

-- Evidence.compare uses the difference to the reference for coasting or
-- a second lift. With modelled pedals, compare measured amounts directly.
local function proofPass(pass,skill)
  if not skill.own then return pass end
  local d=pass.detail
  local detail=setmetatable({[skill.own]=d[skill.field]}, {__index=d})
  return setmetatable({detail=detail}, {__index=pass})
end

local function result(a)
  local o=a.o
  local gain=median(o.base,'segment')-median(a.after,'segment')
  local before,after=median(o.base,'ms'),median(a.after,'ms')
  local supported=0
  for i,r in ipairs(a.after) do
    local proof=Evidence.compare(proofPass(o.base[i].pass,o.skill),proofPass(r.pass,o.skill),o.id)
    if proof.verified then supported=supported+1 end
  end
  local held=gain>=cfg.lesson.betterMs and supported>=2
  local title=held and 'The change held' or math.abs(gain)<cfg.lesson.betterMs and 'Similar split'
    or gain>0 and 'Faster split, cause open' or 'Time went back up'
  local section=math.abs(gain)<.5 and 'unchanged'
    or fmt('%.3f s %s',math.abs(gain)/1000,gain>=0 and 'faster' or 'slower')
  local text=fmt('T%d    %s. Solo lap median %s to %s. Section %s. %d of 3 pairs supported the change.',
    o.k,title,U.formatLap(before),U.formatLap(after),section,supported)
  if o.context:find('?',1,true) then text=text..' Some conditions unknown.' end
  return {k=o.k,title=title,text=text,held=held,gain=gain,before=before,after=after,supported=supported}
end

function Plateau:finish(app,lap)
  local a=self.active
  if a then
    if not lap.plateau then return end  -- the out-lap after accepting
    local b=a.o
    local phase=lap.plateau-a.warmup
    local coach=phase==1 or phase==2
    local pass=lap.turns and lap.turns[b.k]
    if lap.plateau~=a.finished+1 or not clean(lap) or other(app) or app.support.choice~=a.choice
        or lap.help~=(coach and 'adaptive' or 'solo') or (not coach and lap.varied) then
      self:cancel(app,'The run needs clear, complete laps in the planned mode. No result recorded.')
      return
    end
    if context(lap)~=b.context or not sample(pass,b.skill) or not Evidence.matches(b.ref,pass)
        or pass.help~=(coach and 'guided' or 'solo') then
      self:cancel(app,'Timing, reference or approach changed. No clear comparison.')
      return
    end
    if coach then
      if not (lap.coached and lap.coached[b.k]) then
        self:cancel(app,'The cue did not reach you. Keep the HUD open or enable the voice, then try again.')
        return
      end
    else
      local rows=phase<=0 and b.base or a.after
      if phase>0 and not Evidence.matches(b.base[phase-2].pass,pass) then
        self:cancel(app,'Approach speeds differed. No clear comparison.')
        return
      end
      rows[#rows+1]={ms=lap.timeMs,segment=pass.segmentMs,pass=pass}
    end
    a.finished=a.finished+1
    if #a.after==3 then self.last,self.active=result(a),nil end
    return
  end
  if other(app) or lap.plateau or lap.profileTest or lap.help=='memory' or app.track==nil then return end
  if not clean(lap) or not context(lap) then return end
  if lap.help~='solo' and lap.help~='guided' and lap.help~='adaptive' then return end
  if lap.help=='adaptive' and not lap.helpMap then return end
  local rows=self.rows
  local prior=rows[#rows]
  local mode,map=lap.help,lap.helpMap
  if prior and (prior.track~=app.track or prior.mode~=mode or prior.map~=map or prior.context~=context(lap)) then
    self.rows,self.offer={},nil
    rows=self.rows
  end
  rows[#rows+1]={ms=lap.timeMs,track=app.track,context=context(lap),conditions=lap.conditions,
    mode=mode,map=map,turns=lap.turns}
  if #rows>10 then table.remove(rows,1) end
  if #rows==10 then self.offer=offerFor(app,rows) end
end

function Plateau:summary()
  local a=self.active
  if a then
    local count=a.finished-a.warmup
    if count<0 then return fmt('Baseline   %d/3 Solo laps before T%d practice.',a.finished,a.o.k) end
    if count<2 then return fmt('T%d   %s   %d/2 practice laps.',a.o.k,a.o.title,count) end
    return fmt('T%d   %d/3 Solo laps to check the change.',a.o.k,count-2)
  end
  if self.offer then return fmt('T%d   %s. Two practice laps available.',self.offer.k,self.offer.title) end
  return self.note or (self.last and self.last.text)
end

return Plateau
