-- Run with luajit tests/school.lua from repository root.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Fake, Synth = require('fake_game'), require('synth')
local cfg = require('src/config')
local world = require('src/track').build(Synth.line(Synth.rectangle(), 1000), {cfg=cfg.track,leftSign=1})
local st = Fake.install({track=world})
assert(require('src/sim').selfTest())
local School = require('src/school')
local Panel = require('src/school_panel')
local Support = require('src/support')
local function lap(v, ms)
  local r = {help='solo',quality='clean',complete=true,valid=true,n=80,timeMs=ms or 80000,
    t={},v={},gas={},brake={},turns={
      {valid=true,id='ok',lossMs=70,exitMs=60,help='solo',detail={brakeRelM=-60,brakeKmh=135}},
      {valid=true,id='ok',lossMs=20,exitMs=30,help='solo',detail={brakeRelM=-18,brakeKmh=100}},
    }}
  for i=1,r.n do
    r.t[i],r.v[i],r.gas[i],r.brake[i] = i*120, v or 82, i>=18 and .80 or 0, 0
  end
  r.brake[8],r.brake[9],r.brake[10],r.brake[11] = .8,.65,.42,.19
  return r
end
local app = { carId='gt3',trackId='silverstone',dataDir='/records',n=80,settings={},car={speedKmh=0},
  support=Support.new(),best=lap(82,80000),recorder={},segs={{from=6,to=30},{from=30,to=60}},
  track={corners={{name='T1',dir='right',severity='tight',startCell=10,apexCell=15,endCell=25},
    {name='T2',dir='left',severity='fast',startCell=36,apexCell=40,endCell=45}}}}
local s = School.new(app)
app.school = s
local function start(i, solo)
  s.page, s.turn = i, 1
  if School.chapters[i].ask then s:answer(School.chapters[i].answer) end
  assert(s:start(app, solo), s.feedback)
end
local function finish(l) s:finish(app, l or lap()) end
local function draw(click, W)
  st.texts,st.click = {},click
  Panel.draw(app,W or 420)
  assert(not st.click, 'Missing button ' .. tostring(click))
  return table.concat(st.texts,' ')
end
assert(#School.chapters == 13)
for i=1,8 do
  s.page = i
  s:answer(3-School.chapters[i].answer)
  assert(not s.known[i] and not s:start(app))
  assert(draw():find('Try again'))
  draw(School.chapters[i].options[School.chapters[i].answer])
  assert(s.known[i] and not s.passed[i])
end
assert(not s:start(app), 'no Guided baseline')
app.support.stats.guidedMs = 80000
local function uiTest()
  for i=1,13 do
    s.page = i
    for _,width in ipairs({ 280,420,560,900 }) do
      assert(draw(nil,width):find(School.chapters[i].title,1,true))
    end
  end
  s.page = 1
  draw('Challenges')
  assert(s.page == 9)
  draw('Previous')
  assert(s.page == 13)
  draw('Back to lessons')
  assert(s.page == 1)
  draw('Next turn')
  assert(s.turn == 2)
  draw('Start Solo check')
  assert(app.support.next == 'solo')
  draw('Stop exercise')
  assert(not s.active and app.support.choice == 'auto')
  app.car.speedKmh = 41
  assert(draw():find('Review when parked') and not draw():find('apex marker'))
  app.car.speedKmh = 0
end
uiTest()
app.recorder.lap = lap()
start(1)
finish(app.recorder.lap)
assert(s.active.count == 0, 'must start at next line')
finish(lap(88)) finish(lap(84))
assert(s.active.count == 0)
finish(lap(83)) finish(lap(86))
assert(s.passed[1]=='practice')
start(2)
finish()
local late = lap()
late.turns[1].detail.brakeRelM = -50
finish(late)
assert(s.active.count == 0)
finish() finish()
assert(s.passed[2])
start(3)
finish() finish(lap(100))
assert(s.active.count == 1 and s.feedback:find('Entry'))
finish() finish()
assert(s.passed[3]=='logged' and draw():find('Middle plan'))
start(4)
local lift = lap()
lift.gas[22] = .3
finish(lift)
assert(s.active.count == 0)
finish() finish()
assert(s.passed[4])
start(5)
local drop = lap()
drop.brake[9],drop.brake[10],drop.brake[11]=0,0,0
finish(drop)
assert(s.active.count == 0)
finish() finish()
assert(s.passed[5])
start(6)
finish() finish()
assert(s.active.count == 1)
local gain = lap()
for i=41,80 do gain.t[i] = gain.t[i]-90 end
finish(gain)
assert(s.passed[6])
assert(not s.passed[7], 'race question cannot imply observed racecraft')
start(8)
local missing = lap()
missing.turns[1] = nil
finish(missing)
assert(s.active.count == 0)
missing.boundary = { { valid=true,help='solo',mixed=true,id='ok',lossMs=20 } }
finish(missing)
assert(s.active.count == 0)
finish()
assert(s.passed[8]=='solo' and app.support.choice=='auto')
start(9,true)
local forced = lap()
forced.help = 'guided'
finish(forced)
assert(s.active.count == 0, 'guided lap cannot pass a Solo check')
finish(lap(88)) finish(lap(89)) finish(lap(91))
assert(s.active.count == 0)
finish(lap(89))
local traffic = lap()
traffic.quality = 'traffic'
finish(traffic)
local invalid = lap()
invalid.quality,invalid.valid = 'invalid',false
finish(invalid)
assert(s.active.count == 0)
finish(lap(80)) finish(lap(82)) finish(lap(81))
assert(s.passed[9]=='solo')
start(10)
app.best.timeMs = 79000
finish(lap(92,79500))
assert(s.passed[10]=='solo', 'best should be frozen')
start(11)
local patched=lap()
patched.t[20]=patched.t[19]
finish(patched)
assert(s.active.count==0)
finish() finish()
assert(s.passed[11])
start(12)
finish() finish(traffic) finish() finish()
assert(s.passed[12])
start(13)
local slow=lap()
slow.turns[1].lossMs=1470
slow.boundary = {slow.turns[1]}
slow.turns[1] = nil
finish(slow) finish(slow)
assert(s.active.count==0, 'repeating a major corner loss should block graduation')
finish() finish() finish(lap(83,81000))
assert(s.active.count==0)
finish() finish() finish()
assert(s.passed[13]=='solo')
local restored=School.new(app)
assert(restored.known[7] and restored.passed[13]=='solo' and not restored.active)
assert(restored:summary():find('8 of 8') and restored:summary():find('12 exercises'))
app.n=1000
assert(not School.new(app).known[7])
app.n=80
st.store[s.path]='broken'
assert(not School.new(app).known[7])
st.diskFull=true
s:save()
assert(not s.saved)
st = Fake.install({track=world,remove={'ui.getCursor','ui.offsetCursorY','ui.drawCircleFilled','ui.measureDWriteText'}})
assert(require('src/sim').selfTest())
uiTest()
print('School passed for 8 chapters, 5 challenges, observed limits, frozen baselines, storage and pit controls.')
