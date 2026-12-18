-- Retained behaviour, evidence gates, inaccurate attributions and layout.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Fake, Synth = require('fake_game'), require('synth')
local track = require('src/track').build(Synth.line(Synth.rectangle(), 1000),
  { cfg = require('src/config').track, leftSign = 1 })
local st = Fake.install({track=track})
local Sim = require('src/sim')
assert(Sim.selfTest())
local Profile, Identity = require('src/profile'),require('src/identity')
local function new(car)
  local a = {carId=car or 'GT',trackId='Demo',n=track.n,track=track,car={speedKmh=0},dataDir='test',settings={}}
  a.profile = Profile.new(a)
  a.identity = Identity.new(a)
  return a
end
local function finish(a,id,call,help,bad)
  local lap = {valid=not bad,complete=true,quality=bad and 'invalid' or 'clean',timeMs=83000,
    calls=call, help=help, turns={
      [2]={valid=true,help=help,detail={brakeDiffM=id,throttleDiffM=-7}},
      [3]={valid=true,help=help,detail={brakeDiffM=50,brakeClipped=true,throttleDiffM=1}},
      [4]={traffic=true,detail={brakeDiffM=-55}},
    }}
  a.profile:finish(a,lap)
  a.identity:finish(a,lap)
  a.identity:finish(a,lap) -- duplicate event must not change the radio median
end

local a = new()
assert(a.identity:view(a).laps == 0)
finish(a,28,12,'guided')
finish(a,30,20,'guided')
finish(a,30,20,'guided',true)
assert(not a.identity:view(a).strength and not a.identity:view(a).spot)
finish(a,27,15,'guided')
local v = a.identity:view(a)
assert(v.laps==3 and v.spot.k==2 and v.spot.text:find('braked early'))
assert(v.strength.i==4 and v.strength.hit==6 and v.strength.bends==2 and v.strength.laps==3)
assert(v.skills[1].n==3,'clipped data or traffic contributed')
for _=1,3 do finish(a,21,0,'solo') end
v = a.identity:view(a)
assert(v.quiet==6 and v.solo==3 and v.milestone:find('From Guided to Solo'))
assert(v.radio:find('15 to 0'))
a.diagnosis = {stats={attempts=8,correct=3,solo=3,soloCorrect=1}}
assert(a.identity:summary(a):find('3/8 correct') and a.identity:summary(a):find('Solo 1/3'))
assert(a.identity:summary(a):find('6 of 6 passes'))
local b = new()
v = b.identity:view(b)
assert(v.laps==6 and v.milestone and not v.radio)
local c = new('Other car')
assert(not c.identity:view(c).spot and c.identity:view(c).laps==0)
finish(b,-27,4,'guided')
finish(b,-30,3,'guided')
assert(not b.identity:view(b).spot, 'stale pattern after two changes')
for i=1,12 do finish(b,-30,3,'guided') end
v = b.identity:view(b)
assert(v.laps==12 and v.spot.text:find('braked late') and v.spot.n==12)
local c2 = new('Other car')
for i=1,6 do finish(c2,i%2==0 and 30 or -30,1,'guided') end
assert(not c2.identity:view(c2).spot, 'opposite changes are not a direction')
for i=1,12 do finish(c2,50,1,'guided') end
c2.track = {corners={[1]=track.corners[1],[2]={apexCell=-1},[3]=track.corners[3]}}
assert(not c2.identity:view(c2).spot,'mismatched apex')
a.profile:restart(a)
assert(not a.identity:view(a).radio)
local history = require('src/profile_panel')
a.plateau = {active=true}
st.texts={}
history.draw(a,420)
assert(table.concat(st.texts,' '):find('Finish the active exercise'))
a.plateau=nil

for _,remove in ipairs({{}, {'ui.measureDWriteText'}, {'ui.getCursor','ui.offsetCursorY'}}) do
  Fake.unload()
  st = Fake.install({track=track,remove=remove})
  assert(require('src/sim').selfTest())
  local G, board = require('src/gfx'),require('src/identity_panel')
  local boxes = {}
  local draw = ui.dwriteDrawText
  ui.dwriteDrawText = function(text,size,p,color)
    local right = p.x + G.textWidth(text,size)
    assert(p.x >= 8 and right <= st.window.x-19,'out of bounds: '..text)
    local bottom = p.y + size*1.15
    for _,q in ipairs(boxes) do
      assert(p.x >= q.right or right <= q.x or p.y >= q.bottom or bottom <= q.y,
        'overlap: '..text..' and '..q.text)
    end
    boxes[#boxes+1] = {right=right,x=p.x,y=p.y,bottom=bottom,text=text}
    draw(text,size,p,color)
  end
  for _,w in ipairs({280,348,420,560,820}) do
    st.window.x = w
    local function render(app,click)
      local link
      boxes,st.texts,st.click = {},{},click
      board.draw(app,w,function(tab,k) link=tab..k end)
      assert(not st.click and (not click or link=='Learn2'))
      return table.concat(st.texts,' ')
    end
    assert(render(c):find('Finding your rhythm'))
    assert(render(a,'Review T2 in Learn'):find('3/8 correct'))
    assert(render(b):find('braked late'))
    a.car.speedKmh=25
    assert(render(a)=='')
    a.car.speedKmh=0
    a.profile.active = {}
    assert(render(a)=='')
    a.profile.active=nil
  end
end
print('Driver identity passed for matched history, changing signs, sparse telemetry, radio, self-review and five panel widths.')
