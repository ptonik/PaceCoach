-- Real local profile snapshots. Exercises are optional and never change
-- the driver's selected coaching mode.
package.path='./?.lua;./tests/?.lua;'..package.path
local Fake,Synth=require('fake_game'),require('synth')
local track=require('src/track').build(Synth.line(Synth.rectangle(),1000),
  {cfg=require('src/config').track,leftSign=1})
local state=Fake.install({track=track})
local Sim=require('src/sim')
assert(Sim.selfTest())
local Profile,C,Panel=require('src/profile'),require('src/challenges'),require('src/challenges_panel')
local now=1760000000
Sim.now=function() return now end
local function new(id,car)
  local app={track=track,n=track.n,trackId=id,carId=car or 'GT',car={speedKmh=0},dataDir='test',recorder={lap={}},settings={}}
  app.profile=Profile.new(app)
  app.challenges=C.new(app)
  return app,app.challenges
end
local function attempt(app,ms,mode,brake,options)
  local lap={valid=true,complete=true,quality='clean',help=mode,timeMs=ms,conditions={fuel=20},turns={
    [2]={valid=true,help=mode,detail={brakeRelM=brake,approachKmh=112}}}}
  for k,v in pairs(options or {}) do lap[k]=v end
  app.profile:finish(app,lap)
  app.challenges:finish(app,lap)
  app.challenges:finish(app,lap)
  return lap
end
local function check(app,kind,ms,brake,fuel)
  local test={kind=kind,title=kind,rows={}}
  app.profile.active=test
  for i=1,3 do
    attempt(app,ms+i,'solo',-75+i*brake,{profileTest=test,conditions={fuel=fuel or 20}})
  end
  assert(#test.rows==3 and not app.profile.active)
end
local function draw(a,click,width)
  state.texts,state.click={},click
  Panel.draw(a,width or 420)
  assert(not state.click,click)
  return table.concat(state.texts,' ')
end
local a,c=new('one')
assert(not draw(a):find('Metronome'))
assert(draw(a,'Show challenges'):find('Metronome'))
for i=1,4 do attempt(a,80000,'guided') end
attempt(a,80000,'guided',nil,{traffic=true,quality='traffic'})
for i=1,4 do attempt(a,80000,'guided') end
assert(not c.done[1])
a.best=attempt(a,80300,'guided')
assert(c.done[1] and c.done[1].fact:find('0.300',1,true))
draw(a,'Arm One Shot')
assert(c.shot)
a.recorder.lap.complete=false
c:finish(a,a.recorder.lap)
assert(c.shot,'outlap consumed One Shot')
attempt(a,81200,'guided',nil,{quality='invalid',valid=false})
assert(not c.shot and not c.done[3])
assert(c:arm(a))
c:reset(a)
assert(not c.shot)
assert(c:arm(a))
a.best.timeMs=70000
attempt(a,81000,'guided')
assert(c.done[3] and c.done[3].fact:find('1:21.103',1,true),'target was not frozen')
for i=1,3 do attempt(a,70000,'solo',-90+i,{conditions={fuel=50}}) end
assert(not c.done[2],'known mismatch')
for i=1,3 do attempt(a,79500,'solo',-90+i) end
assert(c.done[2] and c.done[2].fact:find('unknown'))
a.diagnosis={result={turnHit=true,signalHit=true},stats={correct=4,attempts=8}}
c:read(a)
assert(not c.done[4])
a.diagnosis.stats.correct=5
c:read(a)
c:read(a)
assert(c.done[4] and #c.order==4)
local b,bad=new('one','GT-other')
check(b,'transfer',85000,1)
assert(not bad.done[5],'same circuit')
local b2,r=new('two')
check(b2,'transfer',92000,20)
assert(not r.done[5],'brake markers inconsistent')
check(b2,'transfer',92000,2)
assert(r.done[5])
local back,q=new('one')
back.priorBest=a.best
attempt(back,69500,'solo',-95,{mixed=true})
attempt(back,69500,'solo',-95,{turns={[2]={help='guided'}}})
assert(not q.done[6])
attempt(back,69000,'solo',-95)
assert(q.done[6])
for i=1,3 do attempt(back,69000,'solo',-95) end
now=now+7*86400
local ret,w=new('one')
assert(ret.profile.days==7)
check(ret,'cold',69000,2,60)
assert(not w.done[7],'known condition mismatch')
check(ret,'cold',70000,2)
assert(not w.done[7],'too slow')
check(ret,'cold',69000,2)
assert(w.done[7])
local saved,s=new('other')
assert(#s.order==7 and s.done[1].date~=s.done[7].date)
local drawText,G=ui.dwriteDrawText,require('src/gfx')
local cursor,boxes,widthLimit
ui.getCursor=function() return vec2(8,cursor) end
ui.offsetCursorY=function(delta) cursor=cursor+delta end
ui.dwriteDrawText=function(str,size,p,color)
  local r,y=p.x+G.textWidth(str,size),p.y+size*1.15
  assert(p.x>=8 and r<=widthLimit-19,'out of bounds '..str)
  for _,q in ipairs(boxes) do
    assert(r<=q.x or p.x>=q.r or y<=q.t or p.y>=q.b,'overlap '..str..' vs '..q.str)
  end
  boxes[#boxes+1]={str=str,x=p.x,r=r,t=p.y,b=y}
  drawText(str,size,p,color)
end
for _,width in ipairs({300,340,420,560,810}) do
  s.open=false
  cursor,boxes,widthLimit=0,{},width
  assert(draw(saved,nil,width):find('7 / 7'))
  assert(draw(saved,'Show challenges',width):find('Sunday Driver'))
end
saved.car.speedKmh=50
assert(draw(saved)=='')
saved.car.speedKmh=0
Sim.has['ui.getCursor']=false
assert(draw(saved):find('One Shot'))
state.store[s.path]='corrupt'
local z,f=new('last')
assert(f.readOnly)
for i=1,5 do attempt(z,78000,'guided') end
assert(f.done[1] and state.store[s.path]=='corrupt')
print('Seven challenges passed for measured firsts, cold and transfer evidence, privacy, controls and saved history.')
