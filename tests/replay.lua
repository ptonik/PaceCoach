-- Replay comparisons must come from the right car and valid laps.
--   luajit tests/replay.lua
local here = (arg and arg[0] or ''):match('^(.*)/[^/]*$') or '.'
local root = here .. '/..'
package.path = root .. '/?.lua;' .. here .. '/?.lua;' .. package.path

local Real = dofile(root .. '/tools/real_laps.lua')
local Story, Reference = require('story'), require('src/reference')
local Synth, Track = require('synth'), require('src/track')
local world = Track.build((Synth.line(Synth.rectangle(), 1000)), { cfg = require('src/config').track, leftSign = 1 })
local files = Story.storeWithTeacher(world)
local base = 'C:/Users/me/Documents/Assetto Corsa/PaceCoach/ks_synthetic-rect__test_car'
Story.run({ world = world, store = files, laps = 3, learner = {response = .55}, windows = false })

local session = assert(Reference.decode(files[base .. '.session.txt']))
local combo = assert(Reference.decode(files[base .. '.txt']))
local function load(withTeacher)
  return assert(Real.load(Reference.encode(session), withTeacher and Reference.encode(combo)))
end

assert(load(true).reference.timeMs == combo.laps.teacher.timeMs, 'teacher missing')
local a, b, c = session.laps.lap001, session.laps.lap002, session.laps.lap003
assert(a.timeMs > b.timeMs and b.timeMs > c.timeMs, 'expected improving laps')
local solo = load(false)
assert(solo.teacherMs == nil and solo.reference.timeMs == c.timeMs, 'missing solo ghost')
assert(solo.reference.t[980] ~= a.t[980], 'the ghost mirrors the first lap')
-- Exercise the exporter itself in memory, including the recorded-lap
-- path through Story.replay and the ordinary simulated learner.
local function export(text)
  local args = text and { 'out', '--session', 'in' } or { 'out', '1' }
  local data
  local function open(path)
    assert(path == 'in' or path == 'out')
    return {
      read = function() return text end,
      write = function(_, content) data = content end,
      close = function() end,
    }
  end
  local run = assert(loadfile(root .. '/tools/make_replay.lua'))
  setfenv(run, setmetatable({ arg = args, io = { open = open }, print = function() end }, { __index = _G }))
  run()
  assert(data:find('"reconstructed":' .. tostring(text ~= nil), 1, true))
  local rows, prompts = {}, {}
  for row in data:match('"laps":%[(.-)%],"says"'):gmatch('{.-}') do
    rows[#rows + 1] = {
      t0 = tonumber(row:match('"t0":([%d%.]+)')),
      help = row:match('"help":"(%a+)"'), quality = row:match('"quality":"(%a+)"'),
      valid = row:match('"valid":(%a+)') == 'true',
    }
  end
  local says = assert(data:match('"says":%[(.-)%],"calls"'))
  for time, clip in says:gmatch('%[([%d%.]+),"([%w_]+)"') do
    prompts[#prompts + 1] = { time = tonumber(time), clip = clip }
  end
  return rows, package.loaded['src/app'], prompts, data
end

-- Use actual exporter paths for both the reconstructed map and HUD. These
-- turns are numbered from the replay geometry, not an assumed official map.
local second = solo.world.corners[2]
assert(second.name == 'T2' and second.tag == 'T2' and not second.nickname)
local mark = second.apexCell + 2
local label = 'Duża Patelnia'
session.names = { [mark] = {dir=second.dir,label=label} }
local encoded = Reference.encode(session)
assert(encoded:find('name.'..mark..'='..second.dir:sub(1,1):upper()..'|'..label,1,true))
local named = load(false).world.corners[2]
assert(named.name == 'T2 · '..label and named.nickname == label and named.tag == 'T2')
local _, namedApp, _, json = export(encoded)
assert(json:find('"name":"T2 · '..label..'"',1,true) and json:find('"nickname":"'..label..'"',1,true))
assert(namedApp.track.corners[2].name == named.name)
session.names[second.apexCell] = {dir=second.dir,label='Another'}
assert(load(false).world.corners[2].name == 'T2', 'two names converged on one replay turn')
session.names = nil

local function match(points, anchor, direction)
  local t = {n=2000,lengthM=1000,corners={}}
  for _, point in ipairs(points) do
    t.corners[#t.corners+1] = {dir='left',apexCell=point}
  end
  Real.applyNames(t,{n=1000,names={[anchor]={dir=direction or 'left',label='Kurve'}}})
  return t.corners[1].name,t.corners[#points].name
end
local left,right = match({21,181},51)
assert(left=='T1' and right=='T2','ambiguous midpoint')
assert(match({21},966)=='T1 · Kurve','wrap across timing line at 45 m')
assert(match({21},965)=='T1','more than 45 m away')
assert(match({21},11,'right')=='T1','opposite direction')

local simRows, app = export()
local help, quality = Reference.lapFlags(app.laps[1])
assert(simRows[1].help == help and simRows[1].quality == quality, 'missing simulated assistance metadata')
for _, mode in ipairs({ 'guided', 'light', 'route', 'solo', 'memory', 'unknown' }) do
  a.help, a.quality = mode, 'traffic'
  local decoded = assert(Reference.decode(Reference.encode(session))).laps.lap001
  assert(decoded.help == mode and decoded.quality == 'traffic', 'bad help round trip for ' .. mode)
end
a.help, a.quality = 'memory', 'clean'
b.help, b.quality = 'light', 'traffic'
c.help, c.quality = 'solo', 'clean'
local text = Reference.encode(session)
local function firstLap(raw) return assert(Reference.decode(raw)).laps.lap001 end
local legacy = firstLap(text:gsub('help=memory\nquality=clean\n', ''))
assert(legacy.valid and legacy.help == 'unknown' and legacy.quality == 'skip', 'legacy lap credited')
local malformed = firstLap(text:gsub('help=memory\nquality=clean', 'help=solo!\nquality=clean?'))
assert(malformed.help == 'unknown' and malformed.quality == 'skip', 'partial match accepted')
local conflict = firstLap(text:gsub('help=memory', 'valid=0\nvalid=1\nhelp=memory'))
assert(not conflict.valid and conflict.quality == 'invalid', 'validity conflict credited')
local traffic = firstLap(text:gsub('quality=clean', 'valid=0\nquality=traffic'))
assert(not traffic.valid and traffic.quality == 'traffic', 'traffic wrongly treated as a solo miss')
local excluded = firstLap(text:gsub('quality=clean', 'quality=invalid'))
assert(not excluded.valid, 'invalid quality accepted as a personal best')
-- Silent laps stay silent even when the stand-in has enough information
-- to give a full coaching session. The surrounding laps must still speak.
local function replayModes(first, second, third)
  local modes = { first, second, third }
  local laps = {}
  for i, lap in ipairs({ a, b, c }) do
    local copy = {}
    for key, value in pairs(lap) do copy[key] = value end
    copy.help, copy.quality = modes[i], 'clean'
    laps['lap' .. i] = copy
  end
  return export(Reference.encode({ track = session.track, car = session.car, n = session.n, laps = laps }))
end

local quiet, _, silent = replayModes('solo', 'solo', 'solo')
assert(#quiet == 3 and #silent == 0, 'unexpected radio on a solo run')
local mixed, _, prompts = replayModes('guided', 'solo', 'guided')
assert(#mixed == 3 and mixed[2].help == 'solo', 'missing solo lap in mixed session')
local before, after = false, false
for _, p in ipairs(prompts) do
  if p.time < mixed[2].t0 then before = true
  elseif p.time >= mixed[3].t0 then after = true
  else error('voice leaked onto the solo lap at ' .. p.time .. ' s (' .. p.clip .. ')') end
end
assert(before and after, 'guided laps on either side of solo should both speak')

c.valid = false
local rows, played = export(Reference.encode(session))
assert(rows[1].help == 'memory' and rows[1].quality == 'clean', 'memory lap reclassified')
assert(rows[2].help == 'light' and rows[2].quality == 'traffic', 'traffic reclassified')
assert(rows[3].help == 'solo' and rows[3].quality == 'invalid' and not rows[3].valid, 'invalid lap credited')
assert(played.playbackHelp == 'solo', 'lost recorded help at the final timing line')
solo = load(false)
assert(solo.valid[1] and solo.valid[2] and not solo.valid[3], 'lost recorded lap validity')
assert(solo.reference.timeMs == b.timeMs, 'an invalid lap became the session best')
combo.car = 'different_car'
assert(load(true).reference.timeMs == b.timeMs, 'accepted a different car with the same grid')
combo.car, combo.track = session.car, 'different_track'
assert(load(true).reference.timeMs == b.timeMs, 'accepted a different circuit with the same grid')
combo.track, combo.laps.teacher.valid = session.track, false
assert(load(true).reference.timeMs == b.timeMs, 'accepted an invalid teacher')
a.valid, b.valid = false, false
local none = load(true)
assert(not none.reference and #none.samples > 0, 'all-invalid sessions should still play without a ghost')
print('Replay validity, reference matching, assistance, Solo silence and JSON export passed.')
