-- Seven firsts. Store the date and the observation behind each one, never
-- a copy of the input traces. No points, timers or lost achievements.
local Sim, U, Profile = require('src/sim'),require('src/util'),require('src/profile')
local window = require('src/config').lesson.steadyBrakeM
local modes = require('src/support').names
local fmt = string.format
local C = {}
C.__index = C
C.list = {
  {'The Metronome','Five clear laps with the same cue plan. Keep the spread within 0.30 s.'},
  {'Silent Assassin','Beat your three-lap Guided median over three clear Solo laps.'},
  {'One Shot','Set a clean best. Arm one flying lap and finish within 1% of it or faster.'},
  {'The Professor','Read both the turn and the signal correctly on five laps.'},
  {'New Territory',fmt('Repeat a brake point within %d m across three Solo laps on two circuits. Use a transfer check.',window)},
  {'Beat Yesterday','On a Solo lap, beat your saved best from before this session.'},
  {'Sunday Driver','After seven days away, match your earlier Solo median within 1% or go faster in a cold check.'},
}
local MAGIC = 'PACECOACH-FIRSTS 1\n'
local function decode(raw)
  assert(#raw < 2048 and raw:sub(1,#MAGIC)==MAGIC and raw:sub(-1)=='\n')
  local done, order = {}, {}
  for row in raw:sub(#MAGIC+1):gmatch('([^\n]*)\n') do
    local id,date,fact = row:match('^([1-7]) (%S+) ([^%c]+)$')
    id = tonumber(id)
    assert(id and not done[id] and #fact<=180 and (date=='Undated' or date:match('^%d%d%d%d%-%d%d%-%d%d$')))
    done[id],order[#order+1]={date=date,fact=fact},id
  end
  return done,order
end

function C.new(app)
  local c=setmetatable({done={},order={},run={}},C)
  if app.dataDir and not app.playbackHelp then
    c.path=app.dataDir..'/driver-challenges.txt'
    local raw=Sim.loadFile(c.path)
    if raw then
      local ok,done,order=pcall(decode,(raw:gsub('\r\n','\n')))
      if ok then c.done,c.order=done,order else c.readOnly=true end
    end
  end
  return c
end

function C:reset(app)
  self.run,self.shot,self.note,self.open={},nil,nil,false
end

local function award(c,id,fact)
  if c.done[id] then return end
  c.done[id]={date=Sim.dateText(Sim.now()) or 'Undated',fact=fact}
  c.order[#c.order+1]=id
  if not c.path or c.readOnly then return end
  local lines={MAGIC}
  for _,k in ipairs(c.order) do
    local row=c.done[k]
    lines[#lines+1]=fmt('%d %s %s\n',k,row.date,row.fact)
  end
  c.saved=Sim.saveFile(c.path,table.concat(lines))
end

function C:read(app)
  local d=app.diagnosis
  if not app.playbackHelp and d and d.result and d.result.turnHit and d.result.signalHit
      and d.stats and d.stats.correct>=5 then
    award(self,4,fmt('%d complete reads in %d attempts.',d.stats.correct,d.stats.attempts))
  end
end

local function clean(lap)
  return lap and lap.quality=='clean' and lap.valid and lap.complete~=false and not lap.invalid
    and not lap.mixed and not lap.traffic and not lap.requested and lap.help~='memory'
    and type(lap.timeMs)=='number' and lap.timeMs>0 and lap.timeMs<=86400000
end
local function occupied(app)
  return app.recall or (app.school and app.school.active) or (app.profile and app.profile.active)
    or (app.settings and app.settings.repeatCorner) or (app.racecraft and app.racecraft.active) or (app.plateau and app.plateau.active)
end
function C:arm(app)
  if self.shot or self.done[3] or app.playbackHelp or not app.recorder
      or not app.recorder.lap or (app.car.speedKmh or 0)>5 then return end
  if occupied(app) then self.note='Finish the current exercise first.' return end
  if not clean(app.best) then self.note='Set a clean best in clear air first.' return end
  self.shot={target=math.floor(app.best.timeMs*1.01),start=app.recorder.lap,
    pending=app.pendingLap and app.pendingLap.lap}
  self.note='One Shot starts at the next line. Target '..U.formatLap(self.shot.target)..' or faster.'
  return true
end

local function median(rows)
  local a,b,c=rows[1].ms,rows[2].ms,rows[3].ms
  return a+b+c-math.min(a,b,c)-math.max(a,b,c)
end

-- Apply exactly the same known-condition exclusions as the Driver checks.
-- Disclose unknown fields, including a missing manual setup name.
local function medians(c,id,rows,prior,margin,subject)
  if c.done[id] or not prior or #prior~=3 or #rows~=3 then return end
  local ok,note=Profile.matchConditions(rows,prior)
  if not ok then return end
  local ms,baseline=median(rows),median(prior)
  if ms>baseline*(1+margin) or (margin==0 and ms==baseline) then return end
  award(c,id,fmt('%s Solo vs %s %s. %s',U.formatLap(ms),U.formatLap(baseline),subject,note))
end
local function silent(c,p)
  local solo,guided={},{}
  for i=#p.rows,1,-1 do
    local r=p.rows[i]
    if r.track==p.track and r.car==p.car and r.grid==p.grid then
      if #solo<3 then
        if r.help~='solo' then return end
        table.insert(solo,1,r)
      elseif r.help=='guided' then
        guided[#guided+1]=r
        if #guided==3 then break end
      end
    end
  end
  medians(c,2,solo,guided,0,'Guided')
end

local function transfer(c,p,rows)
  local src=p.source
  if not src or src.partial or src.hit<1 or src.track==p.track then return end
  for k,a in pairs(rows[1].turns) do
    local b,d=rows[2].turns[k],rows[3].turns[k]
    if b and d and a.apex==b.apex and a.apex==d.apex and a.brake and b.brake and d.brake
        and a.approach and b.approach and d.approach and math.min(a.approach,b.approach,d.approach)>0
        and math.max(a.approach,b.approach,d.approach)-math.min(a.approach,b.approach,d.approach)<=5 then
      local span=math.max(a.brake,b.brake,d.brake)-math.min(a.brake,b.brake,d.brake)
      if span<=window then
        award(c,5,fmt('T%d spread %.1f m. Also within %d m on another circuit. Three Solo laps each.',k,span,window))
        return
      end
    end
  end
end

function C:finish(app,lap)
  if app.playbackHelp or lap.challengeDone then return end
  lap.challengeDone=true
  local valid=lap.complete and modes[lap.help] and clean(lap)
  if lap.help=='solo' then
    if lap.varied or (lap.helpMap and lap.helpMap:find('[^S]')) then valid=false end
    for _,turn in pairs(lap.turns or {}) do
      if turn.help and turn.help~='solo' then valid=false break end
    end
  end
  local shot=self.shot
  if shot and lap~=shot.start and lap~=shot.pending then
    self.shot=nil
    if not valid or occupied(app) or lap.plateau or lap.profileTest then
      self.note='One Shot ended. The attempt needs one clear lap.'
    elseif lap.timeMs<=shot.target then
      self.note=nil
      award(self,3,U.formatLap(lap.timeMs)..' on one attempt. Target '..U.formatLap(shot.target)..'.')
    else self.note='One Shot missed by '..fmt('%.3f s.',(lap.timeMs-shot.target)/1000) end
  end
  if not valid then self.run={} return end
  if not self.done[1] then
    local run=self.run
    if run.mode~=lap.help or run.map~=lap.helpMap then
      run={mode=lap.help,map=lap.helpMap}
      self.run=run
    end
    run[#run+1]=U.round(lap.timeMs)
    if #run>5 then table.remove(run,1) end
    if #run==5 then
      local span=math.max(unpack(run))-math.min(unpack(run))
      if span<=300 then award(self,1,fmt('Five %s laps within %.3f s.',lap.help,span/1000)) end
    end
  end
  if lap.help~='solo' then return end
  local prior=app.priorBest
  if clean(prior) and U.round(lap.timeMs)<U.round(prior.timeMs) then
    award(self,6,fmt('%s Solo vs %s saved best.',U.formatLap(lap.timeMs),U.formatLap(prior.timeMs)))
  end
  local p=app.profile
  if not p or not p.path or p.readOnly then return end
  local r=p.rows[#p.rows]
  if not r or r.session~=p.session or r.help~='solo' or r.ms~=U.round(lap.timeMs) then return end
  if not self.done[2] then silent(self,p) end
  local t=lap.profileTest
  if not t or #t.rows~=3 or t.rows[3]~=r then return end
  if t.kind=='transfer' then transfer(self,p,t.rows)
  elseif t.kind=='cold' and p.days and p.days>=7 and p.baseline then
    local before=p.baseline[1].at
    local now=t.rows[1].at
    if before and before>0 and now and now-before>=7*86400 then
      medians(self,7,t.rows,p.baseline,.01,fmt('after %d days',p.days))
    end
  end
end
return C
