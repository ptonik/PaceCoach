-- Coordinate and UI fixtures. Numbering follows detected corners, never
-- the quantity of names in a reference photograph or a race entry list.
package.path='./?.lua;./tests/?.lua;'..package.path
local Names=require('src/circuit_names')
local function track(m, rows)
  local t={n=5000,lengthM=m,corners={}}
  for i,r in ipairs(rows) do t.corners[i]={index=i,apexCell=1+math.floor(r[1]*t.n+.5),dir=r[2] or 'right',angleDeg=r[3] or 120} end
  return t
end
local poznan=track(4083,{{.103},{.18,'right',18},{.237,'left'},{.292,'left'},
  {.44},{.53,'left'},{.56},{.65},{.716,'left'},{.738},{.765},{.915}})
Names.apply(poznan,'rs_tor_poznanl-classic')
local expected={'Duża Patelnia',false,'Sławińskiego','Niepojęty','Mała Patelnia','Lewy po Małej Patelni',
  'Wyjście na krótką prostą','Szybki prawy','Dęby','Szykana','Pod Mostek','Prosta w prostą'}
for i,c in ipairs(poznan.corners) do
  assert(c.tag=='T'..i and (c.nickname or false)==expected[i],c.name)
end
assert(Names.find(poznan,'Baba Jaga?')==1 and Names.find(poznan,'Co z DUZA PATELNIA?')==1)
assert(Names.find(poznan,'Why slower on Slawiniak?')==3 and Names.find(poznan,'Uśmiech Szatana')==3)
assert(Names.find(poznan,'MAŁA PATELNIA')==5)
assert(Names.includes(poznan.corners[9],'deby') and Names.includes(poznan.corners[3],'slawin'))
assert(not Names.includes(poznan.corners[12],'T1'))
for _,layout in ipairs({'rs_tor_poznanl-drift','rs_tor_poznanl-ekart','poznan_reverse','unknown'}) do
  Names.apply(poznan,layout)
  assert(poznan.namedCount==0 and not Names.find(poznan,'Sławiniak'))
end
local gp=track(5100,{{.13},{.17,'left'},{.21,'left'},{.24},{.485},{.55,'left'},{.58},{.95}})
Names.apply(gp,'ks_nurburgring-layout_gp_b')
assert(gp.corners[1].nickname=='Castrol-S' and gp.corners[5].nickname=='Dunlop-Kehre')
local k,parts=Names.find(gp,'What about Mercedes Arena?')
assert(not k and #parts==3)
local ring=track(20832,{{.045},{.167,'left'},{.185},{.425},{.581,'left'},{.69},{.819,'left'}})
Names.apply(ring,'ks_nordschleife-nordschleife')
assert(ring.namedCount==7 and ring.corners[1].nickname=='Hatzenbach')
assert(Names.find(ring,'Caracciola Karussell')==5 and Names.find(ring,'brunnchen')==6)
local pack='[SECTION_0]\nIN=0.16\nOUT=0.18\nTEXT=Schwedenkreuz ; local\n[SECTION_1]\nIN=.98\nOUT=.06\nTEXT=Startbogen\n'
for _,id in ipairs({'ks_nordschleife-touristenfahrten','ks_nordschleife-endurance','ks_nordschleife-endurance_cup','ks_nurburgring-layout_sprint_a'}) do
  Names.apply(ring,id,function(p)
    if p<.1 then error('unavailable') end
    if p>.6 then return 'Turn 14' end
    if p>.5 then return 'Karussell' end
  end,pack)
  assert(ring.namedCount==3 and ring.corners[1].nickname=='Startbogen')
  assert(ring.corners[2].nameSource=='layout' and ring.corners[5].nameSource=='game')
  assert(not ring.corners[7].nickname)
end
for _,raw in ipairs({'','T17','Zakręt 12','sector 2','<b>','abc\nheader','Bogus##id',string.rep('x',81)}) do
  assert(not Names.clean(raw),raw)
end
local Ref=require('src/reference')
local txt=Ref.encode{n=5000,car='my_car',track='ks_nordschleife-endurance',names=ring.names,laps={}}
local read=assert(Ref.decode(txt))
assert(read.names[ring.corners[2].apexCell].label=='Schwedenkreuz')
local duplicate=txt..'name.'..ring.corners[2].apexCell..'=L|Other\n'
assert(not Ref.decode(duplicate).names[ring.corners[2].apexCell])
-- Cover real bridge, HUD, compact map, Ask and session writer.
local Story=require('story')
local seen,card,stats=false,false,0
local app,st=Story.run{laps=2,learn=false,windows=false,
  onFrame=function(a,s)
    if s.frame==1 then
      rawset(ac,'getTrackSectorName',function(p)
        assert(p>=0 and p<1)
        stats=stats+1
        if stats==1 then return 'Duża Patelnia' elseif stats==2 then return 'Sławińskiego' end
      end)
      rawset(ac,'getTrackDataFilename',function(file)
        assert(file=='sections.ini')
        return 'track/data/sections.ini'
      end)
      s.store['track/data/sections.ini']='[SECTION_0]\nIN=0\nOUT=1\nTEXT=Schumacher-S'
    end
    if a.state~='ready' or seen then return end
    local c=a.track.corners[1]
    assert(c.name=='T1 · Duża Patelnia' and a.map.corners[1].name=='T1')
    if not a.card or not a.card.ready or a.card.corner.index~=1 then return end
    for _,w in ipairs({300,460,760}) do
      s.window.x,s.texts=w,{}
      script.windowMain(1/60)
      local text=table.concat(s.texts,' ')
      if text:find('Duża Patelnia') then card=true end
      script.windowMap(1/60)
      assert(table.concat(s.texts,' '):find('T1 · Duża Patelnia',1,true))
    end
    seen=true
  end}
assert(seen and card and stats==#app.track.corners)
local E=require('src/engineer')
assert(E.ask(app,'Why am I slow at Slawinskiego?').k==2)
assert(E.ask(app,'Schumacher-S').title=='Which part?')
app.car.speedKmh=0
local function choose(text)
  st.texts,st.click={},text
  script.windowPanel(1/60)
  assert(not app.lastError,app.lastError)
  assert(not st.click,text)
end
if app.diagnosis.pending then choose('Skip to debrief') end
choose('More')
st.inputs={['##PaceCoachCornerSearch']='slawinskiego'}
choose('Track')
choose('T2 · Sławińskiego')
assert(require('src/panel').studyTurn==2)
local log=st.store['C:/Users/me/Documents/Assetto Corsa/PaceCoach/ks_synthetic-rect__test_car.session.txt']
assert(log and log:find('R|Duża Patelnia',1,true))
assert(Ref.decode(log).names[app.track.corners[2].apexCell].label=='Sławińskiego')
print('Names passed for Tor Poznań, GP, Nordschleife, layout-specific sections, fallback, questions, HUD, map and recording.')
