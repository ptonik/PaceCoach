-- Saves and loads laps and the learned grip for one car + track pair.
-- Uses its own plain-text format so the exact same code runs in the tests and
-- in the game. File access is injected; this module never touches `io`.
--
-- File layout:
--   PACECOACH 1
--   track=...
--   car=...
--   n=2000
--   grip.lat=1.02,1.05,0,0
--   grip.brake=1.1
--   [lap best]
--   timeMs=83456
--   source=player
--   help=guided          (optional, recorded assistance level)
--   quality=clean        (optional, eligibility for comparison)
--   t=0,12,25,...        (one line per channel, values as scaled integers)

local U = require('src/util')

local Names = require('src/circuit_names')
local Reference = {}
Reference.__index = Reference

local ORDER = { 't', 'v', 'gas', 'brake', 'steer', 'gear', 'x', 'z' }
local SCALE = { t = 1, v = 10, gas = 100, brake = 100, steer = 10, gear = 1, x = 100, z = 100 }

-- deps: { dir = folder, save = function(path, text) -> bool, load = function(path) -> text | nil }
function Reference.new(deps)
  local self = setmetatable({}, Reference)
  self.dir, self.save, self.load = deps.dir, deps.save, deps.load
  return self
end

function Reference:path(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.txt'
end

function Reference.encode(data)
  local out = { 'PACECOACH 1' }
  out[#out + 1] = 'track=' .. tostring(data.track)
  out[#out + 1] = 'car=' .. tostring(data.car)
  out[#out + 1] = 'n=' .. tostring(data.n)
  if data.left then out[#out + 1] = 'left=' .. tostring(data.left) end
  if data.names then
    local cells = {}
    for i,r in pairs(data.names) do
      if type(i)=='number' and i%1==0 and i>=1 and i<=data.n and type(r)=='table' and
          (r.dir=='left' or r.dir=='right') and Names.clean(r.label) then cells[#cells+1]=i end
    end
    table.sort(cells)
    for _,i in ipairs(cells) do
      local r=data.names[i]
      out[#out+1]='name.'..i..'='..(r.dir=='left' and 'L' or 'R')..'|'..Names.clean(r.label)
    end
  end
  if data.grip then
    local lat = {}
    for i, v in ipairs(data.grip.lat or {}) do lat[i] = string.format('%.3f', v) end
    out[#out + 1] = 'grip.lat=' .. table.concat(lat, ',')
    out[#out + 1] = 'grip.brake=' .. string.format('%.3f', data.grip.brake or 0)
  end
  local names = {}
  for name in pairs(data.laps or {}) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    out[#out + 1] = Reference.encodeLap(name, data.laps[name])
  end
  for _, chunk in ipairs(data.chunks or {}) do out[#out + 1] = chunk end   -- laps encoded earlier
  return table.concat(out, '\n') .. '\n'
end

-- Legacy laps remain usable for timing and ghosts. Missing or unfamiliar
-- assistance data must never turn them into evidence of unaided practice.
local HELP = { adaptive = true, guided = true, light = true, route = true, solo = true, memory = true, unknown = true }
local QUALITY = { clean = true, invalid = true, traffic = true, skip = true }
function Reference.lapFlags(lap)
  local help = HELP[lap.help] and lap.help or 'unknown'
  local quality = QUALITY[lap.quality] and lap.quality or 'skip'
  local valid = lap.valid ~= false and quality ~= 'invalid'
  if not valid and quality == 'clean' then quality = 'invalid' end
  return help, quality, valid
end

-- One lap as text, without a trailing newline.
function Reference.encodeLap(name, lap)
  local out = { '[lap ' .. name .. ']' }
  out[#out + 1] = 'timeMs=' .. string.format('%d', U.round(lap.timeMs or 0))
  out[#out + 1] = 'source=' .. tostring(lap.source or 'player')
  if lap.pedals == 'derived' or lap.pedals == 'measured' then out[#out+1] = 'pedals='..lap.pedals end
  local help, quality, valid = Reference.lapFlags(lap)
  if not valid then out[#out + 1] = 'valid=0' end
  if lap.help or lap.quality then
    out[#out + 1] = 'help=' .. help
    out[#out + 1] = 'quality=' .. quality
    if lap.helpMap and lap.helpMap:match('^[GLRSM]+$') then out[#out+1] = 'helpMap=' .. lap.helpMap end
  end
  for _, ch in ipairs(ORDER) do
    local scale, src, vals = SCALE[ch], lap[ch], {}
    for i = 1, lap.n do vals[i] = string.format('%d', U.round((src[i] or 0) * scale)) end
    out[#out + 1] = ch .. '=' .. table.concat(vals, ',')
  end
  return table.concat(out, '\n')
end

local function numbers(text, scale)
  local arr = {}
  for item in text:gmatch('[^,]+') do
    local v = tonumber(item)
    if not v then return nil end
    arr[#arr + 1] = v / scale
  end
  return arr
end

-- Returns data, or nil and a reason.
function Reference.decode(text)
  if type(text) ~= 'string' or not text:match('^PACECOACH 1') then
    return nil, 'not a No Notes lap file'
  end
  local data,seen = { laps = {} },{}
  local lap
  for line in text:gmatch('[^\r\n]+') do
    local name = line:match('^%[lap ([%w_]+)%]$')
    if name then
      lap = { source = 'player' }
      data.laps[name] = lap
    else
      local key, value = line:match('^([%w%.]+)=(.*)$')
      if key and lap then
        if key == 'timeMs' then
          lap.timeMs = tonumber(value)
        elseif key == 'source' then
          lap.source = value
        elseif key == 'pedals' and (value == 'derived' or value == 'measured') then
          lap.pedals = (lap.pedals == 'derived' and 'derived' or value)
        elseif key == 'valid' then
          lap.wasValid = lap.wasValid ~= false and value == '1'
        elseif key == 'helpMap' and #value <= 1000 and value:match('^[GLRSM]+$') then
          lap.helpMap = value
        elseif key == 'help' then
          lap.help = lap.help and 'unknown' or value
        elseif key == 'quality' then
          if value == 'invalid' then lap.wasValid = false end
          lap.quality = lap.quality and 'skip' or value
        elseif SCALE[key] then
          lap[key] = numbers(value, SCALE[key])
        end
      elseif key and key:match('^name%.[1-9]%d*$') and not lap then
        local i=tonumber(key:sub(6))
        local dir,name=value:match('^([LR])|(.+)$')
        local label=Names.clean(name)
        if i and i<=(data.n or 0) then
          data.names=data.names or {}
          if seen[i] then data.names[i]=nil
          elseif dir and label then data.names[i]={dir=dir=='L' and 'left' or 'right',label=label} end
          seen[i]=true
        end
      elseif key == 'track' then
        data.track = value
      elseif key == 'car' then
        data.car = value
      elseif key == 'n' then
        data.n = tonumber(value)
      elseif key == 'left' then
        data.left = tonumber(value)
      elseif key == 'grip.lat' then
        data.grip = data.grip or {}
        data.grip.lat = numbers(value, 1) or {}
      elseif key == 'grip.brake' then
        data.grip = data.grip or {}
        data.grip.brake = tonumber(value)
      end
    end
  end
  if not data.n then return nil, 'missing grid size' end
  -- Drop laps that are damaged or were recorded on another grid.
  for name, l in pairs(data.laps) do
    local ok = l.timeMs ~= nil
    for _, ch in ipairs(ORDER) do
      if type(l[ch]) ~= 'table' or #l[ch] ~= data.n then ok = false end
    end
    if ok then
      l.n, l.valid, l.complete = data.n, l.wasValid ~= false, true
      l.help, l.quality, l.valid = Reference.lapFlags(l)
    else
      data.laps[name] = nil
    end
  end
  return data
end

-- Loads the file for a car + track pair. Always returns a usable table.
-- Laps recorded on a different grid size are discarded; grip is kept.
function Reference:loadCombo(trackId, carId, n)
  local fresh = { track = trackId, car = carId, n = n, laps = {} }
  local text = self.load(self:path(trackId, carId))
  if not text then return fresh, 'no file yet' end
  local data, err = Reference.decode(text)
  if not data then return fresh, err end
  if data.track ~= trackId or data.car ~= carId then return fresh, 'wrong car or track' end
  fresh.grip = data.grip
  if data.n == n then
    for name, lap in pairs(data.laps) do
      if lap.valid and lap.timeMs > 0 then fresh.laps[name] = lap end
    end
  end
  return fresh
end

function Reference:saveCombo(data)
  return self.save(self:path(data.track, data.car), Reference.encode(data)) and true or false
end

-- A lap sent by a faster friend: their lap file for the same car and track,
-- renamed to end in .teacher.txt. Returns a lap or nil.
function Reference:importPath(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.teacher.txt'
end

-- The fastest lap in a lap file's text, if it fits this track grid.
function Reference.fastest(text, n, source, trackId, carId)
  local data = Reference.decode(text)
  if not data or data.n ~= n then return nil end
  if data.track ~= trackId or data.car ~= carId then return nil end
  local lap, fastest = nil, math.huge
  for _, l in pairs(data.laps) do
    if l.valid ~= false and l.timeMs and l.timeMs > 0 and l.timeMs < fastest then lap, fastest = l, l.timeMs end
  end
  if lap then lap.source = source end
  return lap
end

function Reference:loadImport(trackId, carId, n)
  local text = self.load(self:importPath(trackId, carId))
  if not text then return nil end
  return Reference.fastest(text, n, 'friend', trackId, carId)
end

-- A fast lap for this car and track that the app downloaded from the
-- repository's shared laps, kept so it is there offline too.
function Reference:sharedPath(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.shared.txt'
end

function Reference:loadShared(trackId, carId, n)
  local text = self.load(self:sharedPath(trackId, carId))
  if not text then return nil end
  return Reference.fastest(text, n, 'shared', trackId, carId)
end

-- The last few laps of the current session, for replaying them afterwards.
function Reference:sessionPath(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.session.txt'
end

-- header: { track =, car =, n =, left = }, chunks: laps already encoded with encodeLap.
function Reference:saveSession(header, chunks)
  local text = Reference.encode({ track = header.track, car = header.car, n = header.n, left = header.left,
    names = header.names, laps = {}, chunks = chunks })
  return self.save(self:sessionPath(header.track, header.car), text) and true or false
end

-- Progress history: one line of numbers per session for a car + track pair.
--   PACECOACH-HISTORY 1
--   at=1731234567 best=83456 bench=80123 laps=12 valid=9 braking=72 ...
function Reference:historyPath(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.history.txt'
end

local HISTORY_KEYS = {
  'lessonTurn', 'lessonApex', 'lessonGrid', 'lessonSide', 'lessonSignal',
  'at', 'best', 'bench', 'laps', 'valid', 'ideal', 'fixed',
  'braking', 'speed', 'exits', 'line', 'hands', 'consistency', 'pace', 'window', 'clean', 'steps',
}

function Reference.encodeHistory(list)
  local out = { 'PACECOACH-HISTORY 1' }
  for _, entry in ipairs(list) do
    local parts = {}
    for _, key in ipairs(HISTORY_KEYS) do
      local v = entry[key]
      if type(v) == 'number' and v == v then parts[#parts + 1] = key .. '=' .. string.format('%d', U.round(v)) end
    end
    if type(entry.lessonId) == 'string' and entry.lessonId:match('^%a+$') then
      parts[#parts + 1] = 'lessonId=' .. entry.lessonId
    end
    if #parts > 0 then out[#out + 1] = table.concat(parts, ' ') end
  end
  return table.concat(out, '\n') .. '\n'
end

function Reference.decodeHistory(text)
  local list = {}
  if type(text) ~= 'string' or not text:match('^PACECOACH%-HISTORY 1') then return list end
  local first = true
  for line in text:gmatch('[^\r\n]+') do
    if first then
      first = false
    else
      local entry, any = {}, false
      for key, value in line:gmatch('(%w+)=(%-?%d+)') do
        entry[key], any = tonumber(value), true
      end
      entry.lessonId = line:match(' lessonId=(%a+)')
      if any then list[#list + 1] = entry end
    end
  end
  return list
end

function Reference:loadHistory(trackId, carId)
  return Reference.decodeHistory(self.load(self:historyPath(trackId, carId)))
end

function Reference:saveHistory(trackId, carId, list, keep)
  while keep and #list > keep do table.remove(list, 1) end
  return self.save(self:historyPath(trackId, carId), Reference.encodeHistory(list)) and true or false
end

-- The session written up for a person to read (see report.lua).
function Reference:reportPath(trackId, carId)
  return self.dir .. '/' .. U.safeName(trackId) .. '__' .. U.safeName(carId) .. '.report.txt'
end

function Reference:saveReport(trackId, carId, text)
  return self.save(self:reportPath(trackId, carId), text) and true or false
end

-- Learned grip belongs to the car, not the track, and lives in its own small
-- file so it can be saved often without rewriting whole laps.
function Reference:gripPath(carId)
  return self.dir .. '/car__' .. U.safeName(carId) .. '.grip.txt'
end

function Reference:saveGrip(carId, grip)
  local text = Reference.encode({ track = '-', car = carId, n = 0, grip = grip, laps = {} })
  return self.save(self:gripPath(carId), text) and true or false
end

function Reference:loadGrip(carId)
  local text = self.load(self:gripPath(carId))
  if not text then return nil end
  local data = Reference.decode(text)
  return data and data.grip or nil
end

return Reference
