-- Real Fade and Support, with the game's delayed post-line validity order.
package.path='./?.lua;./tests/?.lua;'..package.path
local Fake,Synth=require('fake_game'),require('synth')
local track=require('src/track').build(Synth.line(Synth.rectangle(),1000),
  {cfg=require('src/config').track,leftSign=1})
local st=Fake.install({track=track})
local Sim=require('src/sim')
assert(Sim.selfTest())
local Plateau,Panel=require('src/plateau'),require('src/plateau_panel')
local Support,Fade=require('src/support'),require('src/fade')

local function new(mode)
  local app={track=track,carId='gt3',trackId='test',n=track.n,
    segs=require('src/metrics').segments(track),car={speedKmh=0},settings={lessons=true},
    recorder={},support=Support.new(),referenceNumber=1,ctx='dry'}
  app.fade=Fade.new(app)
  app.support:select(mode or 'solo')
  app.plateau=Plateau.new(app)
  return app
end
local function start(a)
  local lap={conditions={key=a.ctx,fuel=a.fuel},turns={}}
  a.recorder.lap=lap
  a.support:startLap(lap)
  a.fade:plan(lap)
  a.plateau:plan(a,lap)
  return lap
end
local function drive(a,opt)
  local l=a.recorder.lap or start(a)
  local o=opt or {}
  l.complete,l.valid,l.timeMs=true,not o.cut,o.time or 81000
  l.traffic,l.mixed,l.requested=o.traffic,o.mixed or l.mixed,o.requested
  l.turns[2]={valid=true, id='noTrail', help=l.turnPlan[2], lossMs=o.loss or 280,
    exitMs=o.exit or 160,segmentMs=10000+(o.loss or 280), reference=o.ref or 1,
    detail={measured=true,approachKmh=o.speed or 145,exitKmh=o.v or 88,context=l.conditions.key,
      brakeEndRelM=15-(o.release or 20),releaseDiffM=o.release or 20,brakeDiffM=o.brake,brakeClipped=o.clipped,
      throttleRelM=o.gas or 18}}
  if o.missing then l.turns[2]=nil end
  if l.plateauFocus and not o.noCue then l.coached={[2]=true} end
  start(a)
  a.fade:finish(l)
  a.support:finish(l,a.segs)
  a.plateau:finish(a,l)
  return l
end
local function invite(a)
  for _=1,9 do drive(a) assert(not a.plateau.offer) end
  drive(a)
  local o=assert(a.plateau.offer)
  assert(o.id=='noTrail' and o.k==2 and o.hits==10)
end
local function accept(a)
  invite(a)
  assert(a.plateau:accept(a))
  assert(not a.recorder.lap.plateau)
  drive(a) -- the partial lap when the driver accepted
end
local function draw(a,click,width)
  st.texts,st.click={},click
  Panel.draw(a,width or 420,function(name,k) a.link=name..k end)
  assert(not st.click,click)
  return table.concat(st.texts,' ')
end
local a=new()
invite(a)
for _,w in ipairs({300,420,560}) do
  assert(draw(a,nil,w):find('Brake release'))
end
a.car.speedKmh=50
assert(draw(a)=='' and not a.plateau:accept(a))
a.car.speedKmh=0
a.profile={active={}}
assert(not a.plateau:accept(a))
a.profile=nil
draw(a,'Try two coached laps')
assert(a.plateau.active and not a.recorder.lap.plateau)
drive(a)
local n=a.support.stats.soloN
for i=1,2 do
  local l=drive(a)
  assert(l.plateauFocus.k==2 and l.plateauFocus.attempt==i and l.plateauFocus.id=='noTrail')
  assert(l.help=='adaptive' and not l.adaptive and l.varied)
  for k,m in ipairs(l.turnPlan) do assert(m==(k==2 and 'guided' or 'solo')) end
  assert(a.support.stats.soloN==n)
end
local improved={time=80800,release=8,loss=85,exit=45}
for i=1,3 do
  local l=drive(a,improved)
  assert(l.help=='solo' and not l.varied and not l.plateauFocus)
  assert(a.support.stats.soloN==n+i)
end
local r=assert(a.plateau.last)
assert(not a.plateau.active and r.held and r.supported==3 and r.gain==195 and r.after==80800)
draw(a,'Review T2 technique')
assert(a.link=='Learn2')
draw(a,'Close refresher')
assert(not a.plateau:summary())

-- A previously coached group cannot masquerade as an unaided baseline.
a=new('guided')
accept(a)
for i=1,3 do assert(drive(a,{time=81700}).help=='solo') end
for i=1,2 do assert(drive(a).help=='adaptive') end
for i=1,3 do drive(a,{time=80700,loss=100,release=10,gas=4}) end
assert(a.plateau.last.before==81700 and not a.plateau.last.held)
assert(a.support.choice=='guided' and a.recorder.lap.help=='guided')
a.plateau:reset(a)
assert(not a.plateau:summary())

-- Fast splits alone never earn a verified change. Protect the exit.
for _,o in ipairs({{loss=80,release=20},{loss=80,release=8,v=77},{loss=80,release=8,exit=220}}) do
  a=new() accept(a)
  for _=1,2 do drive(a) end
  for _=1,3 do drive(a,o) end
  assert(a.plateau.last and not a.plateau.last.held)
end
for _,o in ipairs({{noCue=true},{traffic=true},{mixed=true},{cut=true},{requested=2},
    {missing=true},{speed=167},{ref=2}}) do
  a=new() accept(a)
  drive(a,o)
  assert(not a.plateau.active and not a.plateau.last and a.plateau.note)
  assert(a.recorder.lap.mixed,'reject the already-started next attempt')
  if o.noCue then assert(a.plateau.note:find('cue did not reach')) end
end
a=new() accept(a)
a.ctx='wet'
drive(a)
assert(a.plateau.note:find('Conditions') and not a.plateau.active)
a=new() accept(a)
a.settings.repeatCorner=true
drive(a)
assert(not a.plateau.active)
a=new() accept(a)
draw(a,'Stop refresher')
assert(not a.plateau.active and a.support.choice=='solo')
a=new() invite(a)
draw(a,'Keep driving')
drive(a)
assert(not a.plateau:summary())
for _,series in ipairs({'faster','slower','no signal','clipped','new tyres','fuel','missing data','cut','traffic'}) do
  a=new()
  for i=1,10 do
    local opt={}
    if series=='faster' then opt.time=81200-i*40 end
    if series=='slower' then opt.time=81200+i*40 end
    if series=='no signal' then opt.release=2 end
    if series=='clipped' then opt.release,opt.brake,opt.clipped=2,35,true end
    if series=='new tyres' and i==5 then a.ctx='soft' end
    if series=='fuel' then a.fuel=12-i end
    if series=='missing data' then opt.missing=i==9 end
    if series=='cut' then opt.cut=i==3 end
    if series=='traffic' then opt.traffic=i==4 end
    drive(a,opt)
  end
  assert(not a.plateau.offer,series)
end
print('Plateau passed for matched pace, specific cues, same-turn delivery, delayed validity, exit checks and Solo comparisons.')

-- Exercise the shipped app, including the actual Coach button, in a frozen
-- session. The scripted AI teacher doesn't guarantee measured pedals.
local Story=require('story')
local function fullRun(channel)
  local focus,ended
  local app=Story.run{laps=16,learn=false,windows=channel=='hud',
    onFrame=function(driver,state)
      if state.frame==1 then
        driver.support:select('solo')
        driver.settings.voice=channel=='voice'
      end
    end,
    onLap=function(driver,state,i)
      local p,l=driver.plateau,driver.laps[i]
      if i==10 then
        local o=assert(p.offer)
        assert(o.skill.own=='coastDiffM' and o.skill.field=='coastM',
          'Use measured coasting instead of estimated throttle onset')
        focus=o.k
        local v=driver.car.speedKmh
        driver.car.speedKmh=0
        local function click(button)
          state.click=button
          script.windowPanel(1/60)
          assert(not driver.lastError,driver.lastError)
          assert(not state.click,'Missing button '..button)
        end
        if driver.diagnosis.pending then click('Skip to debrief') end
        click('Try two coached laps')
        assert(p.active)
        driver.car.speedKmh=v
      elseif i==12 and channel=='off' then
        assert(not p.active and not p.last and p.note:find('cue did not reach'))
        ended=true
      elseif (i==12 or i==13) and channel~='off' then
        assert(l.help=='adaptive' and l.coached and l.coached[focus])
        for k,m in ipairs(l.plan) do assert(m==(k==focus and 'guided' or 'solo')) end
      elseif i>=14 then
        assert(l.help=='solo' and l.calls==0)
      end
    end}
  if channel=='off' then assert(ended) else
    assert(app.plateau.last and not app.plateau.last.held)
    assert(math.abs(app.plateau.last.before-app.plateau.last.after)<1)
    assert(app.support.stats.soloN==14 and app.support.choice=='solo')
  end
end
fullRun('hud')
fullRun('voice')
fullRun('off')
print('Refresher integration passed for HUD, voice and undelivered cue control.')
