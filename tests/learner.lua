-- Simulated driver for software regressions, never a model of human efficacy.
-- It receives only an actually drawn focus message or an audible remedy
-- clip that started. Navigation, praise, repeat requests, pit notes, planned
-- lessons and queued clips cannot teach it. All settings are hypothetical.
local S = require('src/strings')
local Learner = {}
Learner.__index = Learner

-- Group only instructions with a corresponding control in tests/synth.lua.
-- A faster release changes how much speed is carried into a corner, while
-- changing the braking marker changes the longitudinal braking envelope.
local controls = {
  brakeEarly='brake', brakeLate='earlier', overSlow='speed', noTrail='speed',
  coast='power', throttleLate='power', gasLift='power', exitSlow='power',
  wide='line', busyHands='line', push='explore',
}
local words, clips = {}, {}
for id,control in pairs(controls) do
  local advice = S.remedy[id]
  if advice then
    clips[advice.clip] = control
    words[advice.text:gsub('%%d','#')] = control
  end
end

local function copy(t)
  local out = {}
  for k,v in pairs(t) do out[k] = v end
  return out
end

local function blend(f, to, base, rate)
  for key,default in pairs({lat=1, brake=base.brakeG, coastM=0, off=0}) do
    local current, target = f[key] or default, to[key] or default
    local v = current + rate * (target-current)
    if math.abs(v-default) < .001 then f[key] = nil else f[key] = v end
  end
end

local function clamp(v) return math.max(0,math.min(1,v)) end

-- Independent per-purpose streams keep unassisted exploration repeatable
-- across coaching modes, even when the number of exposures changes.
function Learner:random(key)
  local x = self.rng[key] or (self.seed+key*859433)%2147483646 + 1
  x = x*48271 % 2147483647
  self.rng[key] = x
  return x/2147483647
end

function Learner.new(profile, flaws, base, car, track)
  local self=setmetatable({ fl=flaws, base=base, car=car, track=track,
    p=profile or {}, initial={}, recent={}, rng={}, queue={}, seen={}, log={},
    exposed=0, acted=0, discovered=0, now=0, lap=0 }, Learner)
  self.seed = self.p.seed or 1
  for k in ipairs(track.corners) do self.initial[k] = copy(flaws[k] or {}) end
  return self
end

function Learner:observe(channel, k, payload)
  local control
  if channel=='voice' then control=clips[payload]
  elseif channel=='hud' then control=words[(payload:gsub('%d+','#'))] end
  if not control or not self.initial[k] or not self.sample then return end
  -- One instruction per pass. The same text can render hundreds of times,
  -- a spoken copy may follow, and T1's approach can straddle the line.
  local c = self.track.corners[k]
  local approach = self.lap + (self.sample.pos > (c.apexCell-1)/self.track.n + .5 and 1 or 0)
  if self.seen[k] == approach then return end
  self.seen[k]=approach
  self.exposed = self.exposed+1
  local p = self.p
  local delay = (p.lag or .35) + self:random(1)*(p.jitter or 0)
  local adherence = clamp((p.adherence or 1) - (p.fatigue or 0)*math.max(0,self.lap-1))
  local action = { lap=self.lap, k=k, channel=channel, cue=payload, control=control,
    seenAt=self.now, due=self.now+delay, accepted=self:random(2)<adherence }
  self.log[#self.log+1] = action
  if action.accepted then self.queue[#self.queue+1] = action end
end

function Learner:respond(k, control, amount)
  local rate = clamp(amount)
  if rate == 0 then return end
  local f = self.fl[k] or {}
  self.fl[k]=f
  local function adjust(key, target, default)
    local current = f[key] or default
    local v = current+rate*(target-current)
    if math.abs(v-default)<.001 then f[key]=nil else f[key]=v end
  end
  if control=='brake' or control=='earlier' then
    local current = f.brake or self.base.brakeG
    -- Moving the marker later requires a firmer stop in this model.
    -- Never move it the other way only to approach the fixture's target.
    if (control=='brake' and current<self.base.brakeG)
        or (control=='earlier' and current>self.base.brakeG) then
      adjust('brake',self.base.brakeG,self.base.brakeG)
    end
  elseif control=='speed' then
    adjust('lat',1,1)
    adjust('brake',self.base.brakeG,self.base.brakeG)
  elseif control=='power' then
    adjust('coastM',0,0)
    f.earlyGas, f.lift = nil, nil
  elseif control=='line' then
    adjust('off',0,0)
  elseif control=='explore' then
    rate = rate*.55
    adjust('lat',self.car.lat,1)
    adjust('brake',self.car.brakeG,self.base.brakeG)
  end
end

function Learner:frame(sample)
  local p, changed = self.p, false
  self.sample, self.now = sample, self.now+sample.dt
  local lap = sample.lapCount+1
  if lap~=self.lap then
    self.lap=lap
    if lap>1 then
      -- A share of a cue's immediate effect can be transient. General
      -- forgetting pulls numeric settings back towards the driver's own
      -- initial technique. Neither reads the app's current assistance.
      for k,initial in ipairs(self.initial) do
        local f = self.fl[k]
        local prev=self.recent[k]
        if f and prev and (p.dependence or 0)>0 then
          blend(f,prev,self.base,clamp(p.dependence))
          changed=true
        end
        if f and (p.forgetting or 0)>0 then
          blend(f,initial,self.base,clamp(p.forgetting))
          changed=true
        end
      end
      self.recent={}
      -- Unprompted experiments, including in Solo. Discovery is off in
      -- the demo. Variable profiles share these draws in every arm.
      if #self.initial>0 and self:random(4)<(p.discovery or 0) then
        local k=math.floor(self:random(5)*#self.initial)+1
        self:respond(k,({'brake','speed','power','line'})[math.floor(self:random(6)*4)+1], .25)
        self.discovered=self.discovered+1
        changed=true
      end
    end
  end
  for i=#self.queue,1,-1 do
    local a=self.queue[i]
    if self.now>=a.due then
      table.remove(self.queue,i)
      self.recent[a.k] = self.recent[a.k] or copy(self.fl[a.k] or {})
      a.actedAt = self.now
      self:respond(a.k,a.control,(p.response or .90)+(2*self:random(3)-1)*(p.variation or 0))
      self.acted=self.acted+1
      changed=true
    end
  end
  return changed
end

return Learner
