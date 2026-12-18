-- Records a simulated coaching session as data for the browser replay.
--   luajit tools/make_replay.lua out.json [laps]
--
-- The session is the one tests/story.lua plays: a simulated learner with a
-- different weakness in every corner, who after each lap does what the coach
-- asked for. Every drawing call the HUD makes is captured as it is made, so
-- the replay shows the app's own output, not a mock-up of it.

local here = debug.getinfo(1, 'S').source:sub(2):match('^(.*)/[^/]*$') or '.'
local root = here .. '/..'
package.path = root .. '/?.lua;' .. root .. '/tests/?.lua;' .. package.path

local Story = require('story')
local S = require('src/strings')
local U = require('src/util')
local realIo = io

-- With lap files from a real session instead:
--   luajit tools/make_replay.lua out.json --session <file.session.txt> [--combo <file.txt>]
local target = arg and arg[1] or 'replay.json'
local wantLaps = tonumber(arg and arg[2]) or 30
local sessionFile, comboFile
for i = 2, #(arg or {}) do
  if arg[i] == '--session' then sessionFile = arg[i + 1] end
  if arg[i] == '--combo' then comboFile = arg[i + 1] end
end
local function slurp(path)
  local f = path and realIo.open(path, 'rb')
  if not f then return nil end
  local text = f:read('*a')
  f:close()
  return text
end

local config = require('src/config')
local Track = require('src/track')
local Recorder = require('src/recorder')
local Reference = require('src/reference')
local Synth = require('synth')
local world, runOpts, real
if sessionFile then
  local why
  real, why = dofile(root .. '/tools/real_laps.lua').load(assert(slurp(sessionFile), 'cannot read ' .. sessionFile), slurp(comboFile))
  assert(real, why)
  world = real.world
  runOpts = { world = world, store = real.store, samples = real.samples, fake = real.fake }
else
  world = Track.build((Synth.line(Synth.rectangle(), 1000)), { cfg = config.track, leftSign = 1 })
  runOpts = { world = world, laps = wantLaps }
end
local EVERY = 4                       -- keep one frame in four: 15 per second

-- What each clip says, for the captions (the same words tools/make_voice.sh speaks).
local SPOKEN = {
  brake = 'Brake!', beep = '(beep)', best_lap = 'Best lap', throttle = 'Throttle',
  teacher_ready = 'Teacher lap recorded', brake_harder = 'Brake harder!', ease_off = 'Ease off the brake',
  too_early = 'Too early', turn_in = 'Turn in', wait = 'Wait', full_throttle = 'Full throttle',
  stay_flat = 'Stay on the throttle', move_left = 'Move left', move_right = 'Move right',
  tip_brake_later = 'Brake a little later here', tip_brake_earlier = 'Brake a little earlier here',
  tip_lift = 'No brake, just lift', tip_more_speed = 'Carry more speed',
  tip_patience = 'Be patient with the throttle', tip_throttle_earlier = 'Earlier on the throttle',
  tip_no_coast = 'No coasting', tip_apex = 'Get close to the apex', tip_exit = 'Full throttle on the exit',
  tip_trail = 'Trail the brake into the corner', tip_push = 'Find the limit here',
  tip_steady = 'Same brake point every lap', tip_smooth = 'Smooth hands', tip_less_lock = 'Less steering',
  level_up = 'Level up', licence_up = 'New licence', car_left = 'Car left', car_right = 'Car right',
  three_wide = 'Three wide', clear = 'Clear', streak_3 = 'Three in a row', streak_5 = 'Five in a row',
  streak_10 = 'Ten in a row', streak_20 = 'Twenty in a row. That is a stint.',
  good = 'Good', nice = 'Nice', better = 'Better', thats_it = "That's it", fixed = 'Sorted. Well done.',
}
for _, sev in ipairs({ 'hairpin', 'tight', 'medium', 'fast', 'kink' }) do
  for _, dir in ipairs({ 'left', 'right' }) do
    SPOKEN[sev .. '_' .. dir] = sev:sub(1, 1):upper() .. sev:sub(2) .. ' ' .. dir
  end
end
SPOKEN.then_left, SPOKEN.then_right = 'then left', 'then right'

-- Small JSON writer ---------------------------------------------------------------

local function num(x)
  if x ~= x or x == math.huge or x == -math.huge then return 'null' end
  local s = string.format('%.1f', x)
  s = s:gsub('%.0$', '')
  if s == '-0' then s = '0' end
  return s
end
local function str(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' end
    if c == '\\' then return '\\\\' end
    return string.format('\\u%04x', c:byte())
  end) .. '"'
end

-- Recording ------------------------------------------------------------------------

local palette, paletteN, paletteList = {}, 0, {}
local function color(c)
  c = c or { r = 1, g = 1, b = 1, mult = 1 }
  local key = string.format('%d,%d,%d,%.2f', math.min(255, c.r * 255), math.min(255, c.g * 255),
    math.min(255, c.b * 255), c.mult)
  if not palette[key] then
    palette[key] = paletteN
    paletteN = paletteN + 1
    paletteList[paletteN] = '"rgba(' .. key .. ')"'
  end
  return palette[key]
end

local dict, dictN, dictList = {}, 0, {}
local current = {}
local rowStart = {}                      -- positions in `current` where a HUD row begins
local function emit(call, startsRow)
  local id = dict[call]
  if not id then
    id = dictN
    dict[call] = id
    dictN = dictN + 1
    dictList[dictN] = call
  end
  current[#current + 1] = id
  if startsRow then rowStart[#current] = true end
end

-- Most of a frame is the same as the frame before. Each row of the HUD is
-- cut into short runs of calls, and a frame only lists which runs it uses.
local groups, groupN, groupList = {}, 0, {}
local RUN = 12
local function packed()
  local out, run = {}, {}
  local function flush()
    if #run == 0 then return end
    local key = table.concat(run, ',')
    local id = groups[key]
    if not id then
      id = groupN
      groups[key] = id
      groupN = groupN + 1
      groupList[groupN] = '[' .. key .. ']'
    end
    out[#out + 1] = id
    run = {}
  end
  for i, id in ipairs(current) do
    if rowStart[i] or #run >= RUN then flush() end
    run[#run + 1] = id
  end
  flush()
  return table.concat(out, ',')
end

local path = {}
local function hook()
  rawset(ui, 'drawRectFilled', function(a, b, c, rounding)
    emit(string.format('["r",%s,%s,%s,%s,%d,%s]', num(a.x), num(a.y), num(b.x), num(b.y), color(c), num(rounding or 0)),
      a.x == 0 and b.x >= 459)
  end)
  rawset(ui, 'drawLine', function(a, b, c, thickness)
    emit(string.format('["l",%s,%s,%s,%s,%d,%s]', num(a.x), num(a.y), num(b.x), num(b.y), color(c), num(thickness or 1)))
  end)
  rawset(ui, 'drawCircleFilled', function(p, radius, c)
    emit(string.format('["c",%s,%s,%s,%d]', num(p.x), num(p.y), num(radius), color(c)))
  end)
  rawset(ui, 'dwriteDrawText', function(text, size, pos, c)
    emit(string.format('["t",%s,%s,%s,%s,%d]', str(text), num(size), num(pos.x), num(pos.y), color(c)))
  end)
  rawset(ui, 'pathClear', function() path = {} end)
  rawset(ui, 'pathLineTo', function(p) path[#path + 1] = num(p.x) .. ',' .. num(p.y) end)
  rawset(ui, 'pathStroke', function(c, closed, thickness)
    emit(string.format('["p",[%s],%d,%s,%s]', table.concat(path, ','), color(c), closed and 1 or 0, num(thickness)))
    path = {}
  end)
  -- Keep the intent of right-aligned and centred text, so the page can align
  -- it with its own font instead of with the app's width estimate.
  local G = package.loaded['src/gfx']
  G.textRight = function(text, size, xRight, y, c)
    emit(string.format('["tr",%s,%s,%s,%s,%d]', str(text), num(size), num(xRight), num(y), color(c or G.colors.white)))
  end
  G.textCenter = function(text, size, xCenter, y, c)
    emit(string.format('["tc",%s,%s,%s,%s,%d]', str(text), num(size), num(xCenter), num(y), color(c or G.colors.white)))
  end
end

local frames, says, lapRows = {}, {}, {}
local hooked, count, playsSeen = false, 0, 0
-- Keep the same comparison throughout, even when the coach moves to the limit lap.
-- Load a solo driver's best before recording so their ghost works from frame one.
local teacher = real and real.reference
local clock = 0
local lapStart = { [1] = 0 }

local function ghostAt(lapTimeMs)
  -- The timing line itself can be stored at either end of the lap.
  local t, n = teacher.t, teacher.n
  if lapTimeMs >= teacher.timeMs then return world.points[1].x, world.points[1].z end
  local lo, hi = 1, n
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if t[mid] <= lapTimeMs then lo = mid else hi = mid - 1 end
  end
  local p, q = world.points[lo], world.points[lo % n + 1]
  local t0, t1 = lo == 1 and 0 or t[lo], t[lo + 1] or teacher.timeMs
  local u = t1 > t0 and U.clamp((lapTimeMs - t0) / (t1 - t0), 0, 1) or 0
  return p.x + (q.x - p.x) * u, p.z + (q.z - p.z) * u
end

local app, state, laps, namedTrack
runOpts.onFrame = function(a, st, s, lapIndex)
    if not hooked then
      hooked = true
      hook()
    end
    current, rowStart = {}, {}
    st.window.x, st.window.y = 460, 390
    -- The app checks this flag a quarter-second after the timing line.
    if real then
      if a.track and a.track ~= namedTrack then
        real.labelTrack(a.track)
        namedTrack = a.track
      end
      st.car.isLastLapValid = real.valid[lapIndex - 1] ~= false
      a.playbackMap = real.helpMap[lapIndex]
      a.playbackHelp = real.help[lapIndex] or real.help[#real.laps]
    end
    teacher = teacher or a.teacherLap
    lapStart[lapIndex] = lapStart[lapIndex] or clock
  end
runOpts.afterDraw = function(a, st, s, lapIndex)
    count = count + 1
    -- Story calls onFrame *after* updating. Prime the next mode after this
    -- draw so even the first update over the line uses the recorded help.
    local nextSample = real and real.samples[count + 1]
    if nextSample and nextSample.lapCount ~= s.lapCount then
      a.playbackMap = real.helpMap[nextSample.lapCount + 1]
      a.playbackHelp = real.help[nextSample.lapCount + 1] or a.playbackHelp
    end
    clock = clock + s.dt
    for i = playsSeen + 1, #st.plays do
      says[#says + 1] = string.format('[%.3f,%s,%s]', clock, str(st.plays[i].clip), str(SPOKEN[st.plays[i].clip] or st.plays[i].clip))
    end
    playsSeen = #st.plays
    if count % EVERY ~= 0 or not a.track then return end
    -- Everything the scene needs is worked out on the stand-in's own map.
    local n = world.n
    local f = s.pos * n
    local cell = (math.floor(f) % n) + 1
    local p0, p1 = world.points[cell], world.points[(cell % n) + 1]
    local dx, dz = p1.x - p0.x, p1.z - p0.z
    local len = math.max(1e-6, math.sqrt(dx * dx + dz * dz))
    local off, u = s.offLeftM or 0, f - math.floor(f)
    local x, z = p0.x + dx * u - dz / len * off, p0.z + dz * u + dx / len * off
    local gx, gz = x, z
    if teacher then gx, gz = ghostAt(s.t) end
    local delta
    if teacher then
      local tRef = Recorder.valueAt(teacher, 't', s.pos)
      if cell == 1 and tRef > teacher.timeMs / 2 then tRef = teacher.t[2] * u end
      if cell == n then tRef = teacher.t[n] + (teacher.timeMs - teacher.t[n]) * u end
      delta = U.round(s.t - tRef)
    end
    -- Preserve sub-frame timing and exact progress for same-place comparisons.
    frames[#frames + 1] = string.format('[%.3f,%d,%d,%s,%s,%.3f,%s,%s,%s,%.2f,%.2f,%s,%.2f,%.2f,%s,[%s],%.6f]',
      clock, lapIndex, U.round(s.t), num(x), num(z), math.atan2(dz, dx), num(gx), num(gz),
      num(s.v), s.gas, s.brake, teacher and num(Recorder.valueAt(teacher, 'v', s.pos)) or 'null',
      teacher and Recorder.valueAt(teacher, 'gas', s.pos) or 0, teacher and Recorder.valueAt(teacher, 'brake', s.pos) or 0,
      delta or 'null', packed(), s.pos)
  end
runOpts.onLap = function(a, _, lapNumber, lapMs)
    local f = a.lesson.focus
    local c = f and a.track.corners[f.k]
    local lv = a.level
    local help, quality, valid
    if real then
      help, quality, valid = real.help[lapNumber], real.quality[lapNumber], real.valid[lapNumber]
    else
      help, quality, valid = Reference.lapFlags(a.laps[#a.laps])
    end
    local focus = valid and f and a.focusText(f)
    local short = focus and ((f.streak or 0) > 0 and focus or S.remedy[f.id].short)
    lapRows[#lapRows + 1] = string.format('{"n":%d,"ms":%d,"t0":%.3f,"focus":%s,"vs":%s,"level":%s,"valid":%s,"help":%s,"quality":%s,"turn":%s,"advice":%s}',
      lapNumber, U.round(real and real.laps[lapNumber] or lapMs), lapStart[lapNumber] or 0,
      focus and str(c.name .. ' · ' .. short) or 'null',
      str(S.benchmark[a.coachLabel] or '-'), lv and str(S.level[lv.id]) or 'null',
      tostring(valid), str(help), str(quality), focus and f.k or 'null', focus and str(focus) or 'null')
  end
app, state, laps = Story.run(runOpts)
assert(not app.lastError, app.lastError)
assert(#lapRows > 0 and #frames > 0, 'no complete laps to replay')

-- Track geometry and the teacher's pedals along it, for the scene.
local pts, zone = {}, {}
local n = world.n
for i = 1, n, 2 do
  local p = world.points[i]
  pts[#pts + 1] = num(p.x) .. ',' .. num(p.z)
  local z = 'c'
  if teacher and teacher.brake[i] > 0.1 then z = 'b' elseif teacher and teacher.gas[i] >= 0.9 then z = 'g' end
  zone[#zone + 1] = z
end
local corners = {}
for i, c in ipairs(world.corners) do
  local apex = world.points[c.apexCell]
  local extra = c.nickname and (',"nickname":' .. str(c.nickname)) or ''
  corners[#corners + 1] = string.format('{"name":%s,"tag":%s%s,"dir":%s,"sev":%s,"from":%d,"to":%d,"x":%s,"z":%s,"pos":%.6f}',
    str(c.name), str(c.tag or ('T' .. i)), extra, str(c.dir), str(c.severity),
    math.floor((c.startCell - 1) / 2), math.floor((c.endCell - 1) / 2),
    num(apex.x), num(apex.z), (c.apexCell - 1) / n)
end

local out = {
  '{"fps":', num(60 / EVERY), ',"version":', str(app.version), ',"lengthM":', num(world.lengthM),
  ',"mode":', str(real and 'real' or 'sim'), ',"reconstructed":', tostring(real ~= nil),
  ',"refName":', teacher and str(app.teacherLap and 'Teacher' or 'Session best') or 'null',
  ',"teacherMs":', teacher and tostring(U.round(teacher.timeMs)) or 'null',
  ',"carMs":', real and 'null' or tostring(U.round(Story.carLimitMs(world))),
  ',"hud":[460,390]',
  ',"palette":[', table.concat(paletteList, ','), ']',
  ',"track":[', table.concat(pts, ','), ']',
  ',"zone":', str(table.concat(zone)),
  ',"corners":[', table.concat(corners, ','), ']',
  ',"laps":[', table.concat(lapRows, ','), ']',
  ',"says":[', table.concat(says, ','), ']',
  ',"calls":[', table.concat(dictList, ','), ']',
  ',"runs":[', table.concat(groupList, ','), ']',
  ',"frames":[', table.concat(frames, ','), ']}',
}
local f = assert(realIo.open(target, 'w'))
f:write(table.concat(out))
f:close()
print(string.format('%s: %d frames, %d distinct drawing calls, %d spoken clips, %d laps', target, #frames, dictN, #says, #lapRows))
