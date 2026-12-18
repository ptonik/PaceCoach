-- Matched laps, never an efficacy estimate.
-- Run from the repository root with luajit tests/retention.lua [seed].
-- The same car, circuit, initial technique and seed feed each arm. These
-- deliberately different synthetic drivers are stress tests, not fitted
-- distributions or claims about how anyone learns. Six immediately quiet
-- laps check short-term persistence only. Humans still need delayed tests.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story, Learner = require('story'), require('learner')
local seed = tonumber(arg and arg[1]) or 42

-- Validate mechanisms against a one-turn rig. This test never receives a
-- lesson object. A repeat reminder or ordinary direction does not qualify.
local function unit(p)
  return Learner.new(p,{{brake=.6}},Story.LEARNER,Story.CAR,{n=100,corners={{apexCell=25}}})
end
local function step(d,i) return d:frame{lapCount=i-1,dt=.1,pos=.05} end
local function instruct(d,lap)
  step(d,lap)
  d:observe('voice',1,'tip_brake_later')
  d:observe('hud',1,'Brake about 25 m later.')
end
local d=unit{lag=.25}
step(d,1)
d:observe('hud',1,'Hit the same brake marker again.')
d:observe('voice',1,'hairpin_right')
assert(d.exposed==0)
instruct(d,1)
assert(d.exposed==1 and not step(d,1) and not step(d,1) and step(d,1))
assert(d.acted==1 and d.fl[1].brake>.6)
for _,field in ipairs({'dependence','forgetting'}) do
  local t=unit{lag=0,[field]=.5}
  instruct(t,1)
  assert(step(t,1))
  local peak = t.fl[1].brake
  assert(step(t,2) and math.abs(t.fl[1].brake - (.6+peak)/2)<1e-8)
  assert(step(t,3)==(field=='forgetting'))
end
local early=unit{lag=0}
step(early,1)
early:observe('voice',1,'tip_brake_earlier')
step(early,1)
assert(early.fl[1].brake==.6, 'early-braking driver moved the wrong way')
local tired=unit{fatigue=1,lag=0}
instruct(tired,1)
assert(step(tired,1))
instruct(tired,2)
assert(not step(tired,2) and tired.exposed==2 and tired.acted==1)
local unwilling=unit{adherence=0,lag=0}
instruct(unwilling,1)
assert(not step(unwilling,1) and unwilling.exposed==1 and unwilling.acted==0)
local curious=unit{discovery=1,seed=seed}
for i=1,40 do step(curious,i) end
assert(curious.exposed==0 and curious.discovered==39 and curious.fl[1].brake>.6)

local profiles = {
  -- Deterministic software fixture. A single cue can close 90% of a gap.
  {name='demo', seed=seed},
  -- Delay and jitter in seconds. Adherence is the chance of acting on
  -- a unique cue, decaying with each lap. Response is the fraction of a
  -- synthetic control gap closed, with symmetric variation. Discovery is
  -- the chance of trying a random change after a lap, including in Solo.
  -- Dependence is the transient fraction lost on the next lap. Forgetting
  -- pulls continuous controls back towards the driver's own starting point.
  {name='variable',seed=seed,lag=.4,jitter=.45,adherence=.9,fatigue=.01,
     response=.64,variation=.2,discovery=.35,dependence=.22,forgetting=.015},
}

local function median(t)
  table.sort(t)
  return (t[3]+t[4])/2
end

local function schedule(arm,lap)
  if lap>20 then return 'solo' end
  if arm=='off' then return 'guided' end
  if arm~='refresher' then return arm end
  -- Recreate the explicit experiment, independent of automatic plateau
  -- selection. Ten Auto laps, then two Guided + three Solo, twice.
  if lap<=10 then return 'auto' end
  return (lap-11)%5<2 and 'guided' or 'solo'
end

local function run(profile, arm)
  local measured, heard={},0
  local _,st,laps=Story.run{laps=26, learner=profile, windows=arm~='off',
    onFrame=function(a,state,s,lap)
      -- Assistance is frozen at each line. Select before the next crossing.
      local mode=schedule(arm,state.frame==1 and 1 or lap+1)
      if a.support.choice~=mode then a.support:select(mode) end
      if state.frame==1 and arm=='off' then
        a.settings.voice,a.settings.brakeSound,a.settings.throttleSound=false,false,false
      end
      -- Keep the experiment's memory bounded without touching rendering.
      if state.frame%1000==0 then state.texts={} end
    end,
    onLap=function(a,state,i,ms)
      local r=a.laps[#a.laps]
      assert(r.quality=='clean' and r.valid, 'unexpected invalid lap in synthetic circuit')
      local requested=schedule(arm,i)
      assert(requested=='auto' or r.help==requested)
      if i<=20 then heard=heard+r.calls else
        assert(r.calls==0 and r.help=='solo', 'cues inside quiet window')
        measured[#measured+1]=ms
      end
    end}
  local d=st.learner
  assert(#measured==6)
  for _,event in ipairs(d.log) do assert(event.lap<=20) end
  if arm=='off' or arm=='solo' then assert(d.exposed==0 and heard==0 and d.acted==0) end
  print(string.format('%-8s %-10s %5d %7d %7d %7d %10.3f',profile.name,arm,heard,
    d.exposed,d.acted,d.discovered,median(measured)/1000))
  return laps
end
print('Synthetic checks. 20 training laps + six immediate Solo laps. Seed '..seed)
print('Driver   Training   Clips   Tasks   Acted   Tried  Solo med s')
for _,p in ipairs(profiles) do
  local baseline=run(p,'solo')
  local silent=run(p,'off')
  for i,t in ipairs(silent) do
    assert(math.abs(t-baseline[i])<.1,'Hidden guided instruction changed the car on lap '..i)
  end
  for _,arm in ipairs({'guided','auto','refresher'}) do run(p,arm) end
end
print('Muted Guided matched Solo lap by lap in both profiles.')
