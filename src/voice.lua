-- Plays the co-driver's phrases one after another.
-- Every game call is guarded: if audio does not work on this CSP build the
-- app carries on silently and says so in Diagnostics.

local Sim = require('src/sim')

local Voice = {
  dir = nil,
  index = {},        -- clip name -> length in seconds
  queue = {},
  playing = nil,     -- { clip =, endT = }
  held = {},         -- events kept alive until they have finished
  clock = 0,
  failures = 0,
  disabled = false,
  status = 'not started',
  played = 0,
}

local MAX_QUEUE_AGE_S = 2.5
local GAP_S = 0.05

function Voice.init(dir)
  Voice.dir = dir
  local ok, index = pcall(require, 'sounds/index')
  if ok and type(index) == 'table' then
    Voice.index = index
    Voice.status = 'ready'
  else
    Voice.status = 'sound index missing'
  end
  if not Sim.has['ac.AudioEvent.fromFile'] then
    Voice.disabled = true
    Voice.status = 'audio API not available in this CSP build'
  end
end

local function start(clip, volume)
  local path = Voice.dir .. '/sounds/' .. clip .. '.wav'
  local ok, err = pcall(function()
    local event = ac.AudioEvent.fromFile({ filename = path, use3D = false, loop = false }, false)
    event.cameraInteriorMultiplier = 1
    pcall(function() event.cameraExteriorMultiplier = 1 end)
    pcall(function() event.cameraTrackMultiplier = 1 end)
    event.volume = volume
    event:start()
    Voice.held[#Voice.held + 1] = { event = event, untilT = Voice.clock + (Voice.index[clip] or 1) + 1 }
  end)
  if ok then
    Voice.played = Voice.played + 1
    Voice.status = 'playing'
  else
    Voice.failures = Voice.failures + 1
    Voice.status = 'error: ' .. tostring(err)
    if Voice.failures >= 3 then
      Voice.disabled = true
      Sim.log('voice disabled after repeated errors: ' .. tostring(err))
    end
  end
  return ok
end

-- Mode filtering belongs at the radio, including queued and playing clips.
-- A spotter call must survive even a transition into Solo.
local function allowed(clip, navigation)
  if navigation == 'spotter' or not Voice.mode or Voice.mode == 'guided' then return true end
  if Voice.mode == 'solo' then return false end
  return navigation or (Voice.mode == 'light' and (clip == 'brake' or clip == 'beep'))
end

-- Queues a clip. urgent = true drops everything waiting and speaks now.
-- maxAgeS: drop the clip if it has waited longer than this (for cues that
-- are only worth saying at the moment they apply).
function Voice.say(clip, volume, urgent, maxAgeS, navigation, turn, origin)
  if not allowed(clip, navigation) then return end
  if Voice.disabled or not Voice.dir or (volume and volume <= 0) then return end
  if not Voice.index[clip] then
    Voice.missing = clip                    -- an older sounds folder: stay silent, say so in Diagnostics
    return
  end
  if navigation ~= 'spotter' then
    -- A brake or technique cue cannot interrupt an alongside warning.
    if Voice.playing and Voice.playing.navigation == 'spotter' then return end
    for _,q in ipairs(Voice.queue) do if q.navigation == 'spotter' then return end end
    if Voice.calm then
      if clip == 'good' or clip == 'nice' or clip == 'better' or clip == 'thats_it' then return end
      local brake = clip == 'brake' or clip == 'beep'
      if not navigation and not brake and maxAgeS and maxAgeS <= 2 and clip ~= 'fixed' then
        if Voice.clock < (Voice.nextTechnique or 0) then return end
        Voice.nextTechnique = Voice.clock + 5
      end
      if navigation then maxAgeS = math.min(maxAgeS or 1.8,1.8) end
    end
  end
  if urgent then
    Voice.queue = {}
    if Voice.playing then
      local held = Voice.held[#Voice.held]
      if held then pcall(function() held.event:stop() end) end
      Voice.playing = nil
    end
  end
  Voice.queue[#Voice.queue + 1] = { clip = clip, volume = volume or 1, t = Voice.clock, maxAgeS = maxAgeS, navigation = navigation, turn = turn, origin = origin }
end

function Voice.setMode(mode)
  if Voice.mode == mode then return end
  Voice.mode = mode
  Voice.routeOnly = mode == 'memory' or mode == 'route'
  for i = #Voice.queue, 1, -1 do
    local item = Voice.queue[i]
    if not allowed(item.clip, item.navigation) then table.remove(Voice.queue, i) end
  end
  if Voice.playing and not allowed(Voice.playing.clip, Voice.playing.navigation) then
    local held = Voice.held[#Voice.held]
    if held then pcall(function() held.event:stop() end) end
    Voice.playing = nil
  end
end

-- True while a clip is playing or waiting.
function Voice.talking()
  return Voice.playing ~= nil or #Voice.queue > 0
end

function Voice.update(dt)
  Voice.clock = Voice.clock + dt
  local now = Voice.clock
  if Voice.playing and now >= Voice.playing.endT then Voice.playing = nil end
  for i = #Voice.held, 1, -1 do
    if now >= Voice.held[i].untilT then table.remove(Voice.held, i) end
  end
  while not Voice.playing and #Voice.queue > 0 do
    local item = table.remove(Voice.queue, 1)
    if now - item.t <= (item.maxAgeS or MAX_QUEUE_AGE_S) and not Voice.disabled then   -- stale calls are dropped
      if start(item.clip, item.volume) then
        if item.turn and item.volume > 0 then
          if item.origin and item.origin.plateauFocus then
            item.origin.coached = item.origin.coached or {}
            item.origin.coached[item.turn] = true
          end
          if Voice.onInstruction then Voice.onInstruction('voice', item.turn, item.clip) end
        end
        Voice.playing = { clip = item.clip, navigation = item.navigation, endT = now + (Voice.index[item.clip] or 0.8) + GAP_S }
      end
    end
  end
end

return Voice
