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
Story.run({ world = world, store = files, laps = 3, windows = false })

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
c.valid = false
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
print('Replay reference, timing, validity and car/track matching passed.')
