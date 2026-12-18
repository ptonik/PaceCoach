-- Control runs for the synthetic learner. These are regressions for our
-- coaching rules, never evidence of a benefit to real people.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Story = require('story')
local function run(mode, learn)
  local a, st, laps = Story.run({laps=30, learn=learn, windows=true,
    onFrame=function(app, state)
      if state.frame == 1 then app.support:select(mode) end
    end})
  local s = a.support
  print(string.format('%-7s  scripted response %-5s   %.3f -> %.3f   Solo %d   clips %d',
    mode, tostring(learn), laps[1]/1000, laps[#laps]/1000, s.stats.soloN, #st.plays))
  return a, st, laps
end
local solo, quiet, unassisted = run('solo',true)
local frozen, _, constant = run('auto',false)
local guided, full, training = run('guided',true)
local auto, fading, adaptive = run('auto',true)
assert(#quiet.plays == 0 and solo.support.stats.soloN == 30)
for i,t in ipairs(unassisted) do
  assert(math.abs(t-constant[i]) < 1 and math.abs(t-unassisted[1]) < 1, 'hidden coaching on Solo lap '..i)
end
assert(frozen.cornerResults[1].lossMs > 1400 and frozen.support.stats.soloN == 0)
assert(frozen.support.earned == 'guided' and frozen.fade.turns[1].level == 1)
assert(frozen.fade.turns[4].level == 4, 'one weak corner kept the whole track noisy')
assert(#full.plays > #fading.plays and training[30] < unassisted[30]-1500)
assert(adaptive[30] < constant[30]-1500 and auto.support.stats.soloN >= 6)
assert(math.abs(auto.support.stats.previousMs - auto.support.stats.soloMs) < 2)
assert(guided.support.stats.soloN == 0 and fading.learner.acted > 0)
assert(quiet.learner.acted == 0 and quiet.learner.exposed == 0)
for _,action in ipairs(fading.learner.log) do
  assert(action.actedAt >= action.due and action.due > action.seenAt)
  assert(auto.laps[action.lap].help ~= 'solo', 'Solo issued an intervention')
end

-- Keep the lesson planner active. A rendered tip that does not fit in the
-- HUD, a muted clip and a missing audio API must be as silent as Solo.
local function channels(label, hud, audio, expected, length)
  local app,state,laps = Story.run({laps=length or 5,windows=hud ~= 'hidden',
    fake=audio=='missing' and {remove={'ac.AudioEvent'}} or nil,
    onFrame=function(a,st)
      if st.frame==1 then
        a.support:select('guided')
        if audio=='off' then
          a.settings.voice,a.settings.brakeSound,a.settings.throttleSound=false,false,false
        elseif audio=='mute' then a.settings.voiceVolume=0 end
        if hud=='clipped' then st.window.y=40 end
      end
    end})
  local driver=state.learner
  assert(app.lesson.focus and app.support.mode=='guided')
  if expected then
    assert(driver.acted > 0 and laps[#laps] < laps[1]-300, label)
    for _,a in ipairs(driver.log) do
      assert(a.channel==expected,label)
      if expected=='voice' then
        local heard=false
        for _,play in ipairs(state.plays) do
          if play.clip==a.cue and play.volume>0 and math.abs(play.frame/60-a.seenAt)<.001 then heard=true break end
        end
        assert(heard,'cue accepted before playback began')
      else
        local drawn=false
        for _,t in ipairs(state.texts) do if t==a.cue then drawn=true break end end
        assert(drawn,'lesson was not drawn')
      end
    end
  else
    assert(driver.exposed==0 and driver.acted==0,label)
    for i,ms in ipairs(laps) do assert(math.abs(ms-unassisted[i])<1,label..' leaked at lap '..i) end
  end
  if audio=='off' then assert(#state.plays==0) end
  print(string.format('%-17s  %.3f -> %.3f   acted on %d',label,laps[1]/1000,laps[#laps]/1000,driver.acted))
end
channels('Guided no output','hidden','off',nil,20)
channels('Guided muted','hidden','mute')
channels('Guided no audio','hidden','missing')
channels('Guided clipped','clipped','off')
channels('Guided visual','shown','off','hud')
channels('Guided voice','hidden','on','voice')

-- The wheel button must never silently contaminate the pace history.
local pressed, heard, released, turn
local a, st = Story.run({laps=3,windows=false,onFrame=function(app,state,s,lap)
  if state.frame == 1 then app.support:select('solo') end
  if lap ~= 2 or not app.card then return end
  if not pressed and s.pos > .18 then
    state.buttons.__APP_PACECOACH_HELP = true
    pressed = state.frame
  elseif pressed and state.frame == pressed+1 then
    turn = assert(app.fade.assist)
    assert(app.cueMode == 'guided' and app.recorder.lap.mixed)
    heard = true
  elseif heard and not app.fade.assist then
    assert(app.cueMode == 'solo')
    state.buttons.__APP_PACECOACH_HELP = false
    released = true
  end
end})
assert(pressed and heard and released and a.laps[2].plan[turn]=='guided')
assert(a.laps[2].quality == 'skip' and a.laps[2].help == 'adaptive')
assert(a.support.stats.soloN == 2 and a.support.stats.attempts == 2)
assert(#a.profile.rows == 2 and a.laps[3].calls == 0)

-- Exercise the shipping navigation with the real app and stand-in CSP.
local panel = require('src/panel')
a.car.speedKmh = 0
local function choose(label)
  st.texts, st.click = {}, label
  script.windowPanel(1/60)
  assert(not a.lastError,a.lastError)
  assert(not st.click, 'Missing button '..label)
  return table.concat(st.texts, ' ')
end
for _,w in ipairs({420,560,810}) do
  st.window.x = w
  for _,tab in ipairs({'Coach','Driver','School','Progress','Ask'}) do
    choose(panel.tab == tab and ('[ '..tab..' ]') or tab)
    assert(panel.tab == tab)
  end
  st.inputs = {['##PaceCoachAsk']='Teach me trail braking'}
  choose('Ask coach')
  choose('Open School')
  assert(panel.tab=='School' and a.school.page == 5)
  choose('More')
  st.inputs = {['##PaceCoachSetup']='dry setup'}
  choose('Settings')
  assert(a.settings.setupLabel=='dry setup' and st.bindWidgets>=2)
  choose('Learn')
end
local v = require('src/voice')
v.setMode('guided')
v.say('car_left',1,true,1,'spotter')
v.say('brake',1,true)
v.update(.01)
assert(v.playing and v.playing.clip == 'car_left')
v.say('turn_in',1,true)
assert(v.playing and v.playing.clip == 'car_left')
print('Graduation controls, wheel help, tab navigation, typed follow-up and spotter priority passed.')
