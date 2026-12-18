-- Simulate returning to a saved combination, including a stationary out-lap.
package.path='./?.lua;./tests/?.lua;'..package.path
local Story,Fake,Synth=require('story'),require('fake_game'),require('synth')
local first,s,_,world=Story.run{laps=4,windows=false,learn=false,onFrame=function(a,st)
  if st.frame==1 then a.support:select('solo') end
end}
assert(not first.returnCheck.offer and first.support.stats.soloN==4)
local day=assert(require('src/sim').now())
local function start(store,pits)
  Fake.unload()
  local st=Fake.install{track=world,appDir='.',store=store}
  dofile('./PaceCoach.lua')
  require('src/sim').now=function() return day+8*86400 end
  local a=require('src/app')
  local function draw(where,label)
    st.click,st.texts=label,{}
    script[where](1/60)
    assert(not a.lastError,a.lastError)
    assert(not st.click,label or 'button not found')
    return table.concat(st.texts,' ')
  end
  local idle={pos=pits and .90 or 0,speedMs=0,v=0,t=0,lapCount=0,gas=0,brake=0}
  for i=1,10 do
    st.frame=i
    Fake.drive(idle,{isInPit=pits==true,isInPitlane=pits==true})
    script.update(1/60)
  end
  assert(a.state=='ready' and not a.lastError,a.lastError)
  return a,st,draw
end
local function copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
local a,st,draw=start(copy(s.store),true)
assert(a.returnCheck.offer and a.profile.days==8 and a.profile.baseline)
for _,width in ipairs({300,420,560,780}) do
  st.window.x=width
  for _,surface in ipairs({'windowPanel','windowMain'}) do
    local text=draw(surface)
    assert(text:find('Still got it',1,true) and text:find('8 DAYS LATER'),text)
    assert(not text:find('0:5') and not text:find('T%d') and not text:find('Last session'))
  end
end
local quads=st.quads
script.draw3D()
assert(st.quads==quads and draw('windowMap')=='' and #st.plays==0)
draw('windowMain','Test myself')
assert(a.profile.active and a.support.mode=='solo' and a.car.inPit)
local samples=Synth.drive(world,{latG=1.3,brakeG=1.2,accelG=.45,vmaxMs=70,laps=4.5})
local finished
for i,f in ipairs(samples) do
  st.frame=20+i
  Fake.drive(f)
  script.update(f.dt)
  assert(not a.lastError,a.lastError)
  if a.returnCheck.result then finished=true break end
  assert(a.profile.active,a.profile.note or 'lost check')
  assert(#st.plays==0, 'leaked a cue')
end
assert(finished and #a.returnCheck.result.rows==3 and a.profile.last:find('7%-day'))
assert(a.support.choice=='auto' and not a.diagnosis.pending)
a.car.speedKmh=0
local r=draw('windowPanel')
assert(r:find('Three on your own') and r:find('Cold Solo median'),r)
draw('windowPanel','See driver profile')
assert(require('src/panel').tab=='Driver')
local b,_,panel=start(copy(s.store))
panel('windowPanel','Resume coaching')
assert(not b.returnCheck.offer and not b.profile:arm(b,'cold'))
assert(not panel('windowPanel'):find('Still got it'))
panel('windowPanel','Progress')
panel('windowPanel','Solo')
assert(b.support.mode=='solo' and b.recorder.lap.help=='solo' and b.cueMode=='solo')
local c,state,p=start(copy(s.store))
Fake.drive(samples[60])
script.update(1/60)
assert(not c.returnCheck.offer and not c.profile.active and not c.lastError)
print('Cold return passed on HUD and Panel, blinded choice, pit exit, 3 quiet laps, results, decline and drive-off.')
