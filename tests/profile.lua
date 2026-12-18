-- Driver history and the optional tests, with the actual delayed grading order.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Fake, Synth = require('fake_game'), require('synth')
local track = require('src/track').build(Synth.line(Synth.rectangle(), 1000),
  { cfg = require('src/config').track, leftSign = 1 })
local state = Fake.install({ track = track })
local Sim = require('src/sim')
assert(Sim.selfTest())
local Profile, Panel, Support = require('src/profile'), require('src/profile_panel'), require('src/support')
local now = 1760000000
Sim.now = function() return now end
local function start(app)
  local lap = { filled = 0, turns = {} }
  app.recorder.lap = lap
  app.support:startLap(lap)
  app.profile:startLap(app,lap)
  return lap
end
local function new(car, circuit)
  local app = { dataDir='pace', trackId=circuit or 'test track', carId=car or 'GT3', track=track,
    support=Support.new(), n=track.n, recorder={}, car={speedKmh=0}, settings={} }
  app.profile = Profile.new(app)
  start(app)
  return app
end
local function finish(app,ms,brake,cond,why)
  local lap = app.recorder.lap
  lap.filled, lap.complete, lap.valid, lap.timeMs = 1000, true, not why, ms
  lap.traffic = why == 'traffic'
  lap.conditions = cond or { fuel=18, compound='soft 1', setup='dry / 3%' }
  lap.turns = {
    [2]={valid=true,help=lap.help,detail={brakeRelM=brake, brakeDiffM=22, throttleDiffM=7, reversalDiff=0}},
    [4]={traffic=true, detail={brakeDiffM=77}},
    [7]={detail={offTrack=true, brakeDiffM=10}},
  }
  -- The new lap starts before the game confirms the previous result.
  start(app)
  app.support:finish(lap)
  app.profile:finish(app,lap)
  return lap
end
local function draw(app,click)
  state.texts, state.click = {}, click
  Panel.draw(app,420)
  assert(not state.click, click)
  return table.concat(state.texts,' ')
end

local a = new()
assert(draw(a):find('No repeated misses'))
draw(a,'Start cold check')
assert(a.recorder.lap.help == 'solo' and a.profile.active and a.support.choice == 'solo')
finish(a,81000,-90)
finish(a,83000,-91)
assert(a.support.choice == 'auto' and a.recorder.lap.help == 'solo', 'restore at the end of the third')
finish(a,82000,-93)
assert(a.recorder.lap.help == 'guided' and not a.profile.active)
assert(a.profile.last:find('1:22.000',1,true))
assert(a.profile.counts[1].n == 3 and a.profile.counts[1].hit == 0)
assert(a.profile.counts[2].n == 0 and a.profile.counts[5].soloHit == 3)
assert(draw(a):find('T2 0/3',1,true))
draw(a,'Next skill')
assert(a.profile.saved and not a.profile:arm(a,'cold'))
finish(a,80000,-100,nil,'traffic')
finish(a,80000,-100,nil,'cut')
assert(#a.profile.rows == 3)
local stored = state.store[a.profile.path]
local a2 = new()
assert(a2.profile.session ~= a.profile.session, 'same-second sessions remain distinct')
assert(a2.profile.baseline and a2.profile.baseline[1].conditions.setup == 'dry / 3%')
assert(a2.profile.last == a.profile.last and a2.profile.days == 0)
assert(a2.profile:arm(a2,'cold'))
finish(a2,80000,-90,nil,'traffic')
assert(not a2.profile.active and a2.support.choice == 'auto' and a2.profile.note:find('excluded'))
assert(state.store[a.profile.path] == stored)

now = now + 7 * 86400
local b = new()
assert(b.profile.days == 7)
draw(b,'Start 7-day check')
for i=1,3 do finish(b,80500,-94) end
assert(b.profile.last:find('1.500 s faster',1,true) and b.profile.last:find('Some conditions unknown'))
assert(b.profile.sessions == 2 and b.profile.combos == 1)
local c = new('MX5','other track')
assert(not c.profile.baseline and c.profile.source and c.profile.source.n == 1)
draw(c,'Start transfer check')
for i=1,3 do finish(c,120000,-15*i) end
assert(c.profile.last:find('0/1 turns here, 1/1',1,true), c.profile.last)
assert(not c.profile.last:find('faster'))
assert(c.profile.counts[1].repeats == 2)
local d = new('MX5','other track')
assert(d.profile:arm(d,'cold'))
for i=1,3 do finish(d,117000,-80,{compound='wet'}) end
assert(d.profile.last:find('Conditions changed') and not d.profile.last:find('faster'))
local session = d.profile.session
d.profile:restart(d)
assert(d.profile.session ~= session and not d.profile.active and d.profile.baseline)
d.recorder.lap.filled = 200
assert(not d.profile:arm(d,'cold'))
d.settings.repeatCorner = true
assert(not d.profile:arm(d,'transfer'))
d.playbackHelp = 'guided'
local before = state.store[d.profile.path]
finish(d,79000,-20)
assert(state.store[d.profile.path] == before)
Sim.now = function() return nil end
local e = new()
assert(not e.profile.days)
e.car.speedKmh = 80
assert(not e.profile:arm(e,'cold') and draw(e):find('parked'))
state.store[e.profile.path] = 'corrupt'
local f = new()
assert(f.profile.readOnly)
finish(f,75500,-90)
assert(state.store[f.profile.path] == 'corrupt')
print('Driver profile passed across sessions, checks, timing-line restoration, sparse telemetry, conditions and storage.')
