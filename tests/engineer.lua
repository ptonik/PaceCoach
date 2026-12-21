-- Pit coach, clean-lap matching, contextual follow-ups and input fallback.
package.path = './?.lua;./tests/?.lua;' .. package.path
local E = require('src/engineer')
local function has(s, needle)
  assert(s:find(needle, 1, true), 'Expected ' .. needle .. ' in ' .. s)
end
local function lap(i, ms, segment, speed, brake)
  return { number = i, valid = true, timeMs = ms, help = 'solo', quality = 'clean',
    turns = { [2] = { segmentMs = segment, lossMs = 410, exitMs = 370, help = 'solo', valid = true,
      reference = 5, id = 'brakeEarly', detail = { approachKmh = 141, brakeDiffM = 25,
        context = 'dry', brakeRelM = brake, exitKmh = speed } } } }
end
local a = { track = { corners = { {}, {}, {} } }, car = { speedKmh = 0 },
  lesson = { focus = { k = 2, streak = 0 } }, settings = {}, laps = {}, lapNumber = 0,
  profile = { summary = function() return 'Repeated wheelspin on power.' end },
  school = { summary = function() return 'Chapter 4. Exit speed.' end } }
has(E.ask({}, 'Why?').evidence, 'no corner map')
assert(E.ask(a, 'What is my tyre pressure?').topic == 'help')
assert(E.ask(a, 'Why T99?').tab == 'Track')
has(E.ask(a, 'PB?').evidence, 'clean laps')
has(E.ask(a, 'What would an experienced driver notice?').evidence, 'wheelspin')
has(E.ask(a, 'What should I practice?').evidence, 'Chapter 4')
local trail = E.ask(a, 'Can we do ten minutes on trail braking?')
assert(trail.tab == 'School' and E.ask(a, 'Next drill?', trail).tab == 'School')
assert(E.ask(a, 'Am I ready to turn the racing line off?').tab == 'Progress')
local slow = E.ask(a, 'Why slower here?')
assert(slow.k == 2 and slow.tab == 'Learn')
assert(E.ask(a, 'What about turn 3?', slow).k == 3)
a.laps = { lap(1, 60000, 5400, 100, -90), lap(2, 61000, 5700, 92, -92),
  lap(3, 59000, 5100, 104, -82), lap(4, 60000, 5200, 102, -85) }
for i, quality in ipairs({ 'traffic', 'skip', 'invalid' }) do
  local excluded = lap(4+i, 33000, 100, 200, -50)
  excluded.quality = quality
  a.laps[#a.laps+1] = excluded
end
a.lapNumber = #a.laps
local best = E.ask(a, 'What did I do differently on my fastest lap?')
has(best.title, 'Lap 3')
for _, str in ipairs({'2.000 s faster than lap 2', 'T2', '0.60 s quicker', '104.0 vs 92.0 km/h', '10 m later'}) do
  has(best.evidence, str)
end
assert(E.ask(a, 'What about T3?', best).topic == 'best')
a.laps[2].help = 'memory'
assert(E.ask(a, 'My best lap?').evidence:find('than lap 1'))
a.laps[3].varied, a.laps[3].plan = true, { 'route', 'guided' }
has(E.ask(a, 'PB?').evidence, 'similar conditions')
a.laps[1].plan = { 'solo', 'guided' }
has(E.ask(a, 'PB?').evidence, 'Help varied')
a.laps[1].plan = nil
a.laps[3].varied = false
a.laps[3].conditions = { key = 'different tyres' }
has(E.ask(a, 'PB?').evidence, 'similar conditions')
a.laps[3].conditions = nil
a.laps[1].turns[2].detail.context = 'wet'
has(E.ask(a, 'My best lap?').evidence, 'lack matching')
a.laps[1].turns[2].detail.context = 'dry'
a.laps[2].help = 'solo'
a.settings.mph = true
has(E.ask(a, 'Fastest?').evidence, 'mph')
local why = E.ask(a, 'Why am I slow in corner 2?')
assert(why.tab == 'Learn' and why.k == 2)
has(why.evidence, '25 m')
a.referenceNumber = 6
has(E.ask(a, 'why?', why).evidence, 'earlier reference')
a.support = { stats = { soloMs = 58000, previousMs = 59000, clean = 7, attempts = 8 } }
local solo = E.ask(a, 'Am I improving without help?')
has(solo.evidence, '1.000 s faster')
has(solo.evidence, '7 of your last 8')
a.support.stats.previousMs = 58020
has(E.ask(a, 'Solo?').evidence, 'held steady')

local Fake, Synth = require('fake_game'), require('synth')
local track = require('src/track').build(Synth.line(Synth.rectangle(), 1000),
  { cfg = require('src/config').track, leftSign = 1 })
for _, remove in ipairs({ {}, { 'ui.getCursor', 'ui.offsetCursorY', 'ui.textColored' } }) do
  Fake.unload()
  local st = Fake.install({ track = track, remove = remove })
  local sim = require('src/sim')
  assert(sim.selfTest())
  local panel = require('src/engineer_panel')
  local nav, selected
  local function render(click)
    st.texts, st.click = {}, click
    panel.draw(a, st.window.x, function(tab, k) nav, selected = tab, k end)
    assert(not st.click, 'Missing button ' .. tostring(click))
    return table.concat(st.texts, ' ')
  end
  a.pitChat = nil
  for _, width in ipairs({300, 420, 560, 900}) do
    st.window.x = width
    render('Why slower here?')
    has(render(), 'earlier reference')
    render('Study T2')
    assert(nav == 'Learn' and selected == 2)
    render('Teach trail braking')
    has(render(), 'Trail braking')
    render('Open School')
    assert(nav == 'School' and a.school.page == 5)
    render('Back')
    render('Clear')
  end
  sim.has['ui.inputText'] = true
  rawset(ui, 'inputText', function() return 'What changed on my fastest lap?', true end)
  has(render('Ask coach'), 'Lap 3')
  rawset(ui, 'inputText', function() error('input API unavailable') end)
  render('Spot my habits')
  has(render(), 'wheelspin')
  a.car.speedKmh = 90
  has(render(), 'parked')
  a.car.speedKmh = 0
end
print('Pit coach passed for lap evidence, mode and condition matching, follow-ups, typing and button fallback.')
