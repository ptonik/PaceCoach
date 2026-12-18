-- Top-down track map. The overlay and the larger map in the pits share
-- geometry, but each keeps its own projected paths and label positions.

local G = require('src/gfx')
local U = require('src/util')

local Map = {}
local C = G.colors

-- Builds the reduced point lists once per track.
function Map.prepare(track)
  local n, pts = track.n, track.points
  if n < 16 or not track.bounds then return nil end
  local m = { xs = {}, zs = {}, count = math.min(n, 400), bounds = track.bounds,
    flip = track.leftSign or 1, corners = {}, layouts = {} }
  for i = 1, m.count do
    local p = pts[1 + math.floor((i - 1) * n / m.count)]
    m.xs[i], m.zs[i] = p.x, p.z
  end
  for _, c in ipairs(track.corners) do
    local cells = U.forward(c.startCell, c.endCell, n)
    local count = math.min(cells, 24) + 1
    local xs, zs = {}, {}
    for i = 1, count do
      local j = U.round((i - 1) * cells / math.max(1, count - 1))
      local p = pts[U.wrapIndex(c.startCell + j, n)]
      xs[i], zs[i] = p.x, p.z
    end
    local apex = pts[c.apexCell]
    m.corners[#m.corners + 1] = {
      xs = xs, zs = zs, count = count, name = c.tag or c.name, title = c.nickname and c.name, severity = c.severity,
      apexX = apex.x, apexZ = apex.z, index = c.index,
    }
  end
  m.startDX, m.startDZ = pts[2].x - pts[n].x, pts[2].z - pts[n].z
  return m
end

local function overlap(a, b)
  return math.abs(a.x - b.x) < a.rx + b.rx + 2 and math.abs(a.y - b.y) < a.ry + b.ry + 2
end

-- A crowded label yields to the active turn. Prefer covering a neighbouring
-- number over obscuring the road, and always leave space for the car at the apex.
local function penalty(l, p)
  local road = l.road
  if math.abs(p.x - p.ax) < p.rx + 6 and math.abs(p.y - p.ay) < p.ry + 6 then return 300 end
  if math.abs(p.x - road[1]) < p.rx + 8 and math.abs(p.y - road[2]) < p.ry + 8 then return 200 end
  for i = 1, #road, 2 do
    if math.abs(p.x - road[i]) < p.rx + 5 and math.abs(p.y - road[i + 1]) < p.ry + 5 then return 200 end
  end
  for _, other in ipairs(l.turns) do
    if not other.hidden and overlap(p, other) then return 100 end
  end
  return 0
end

-- Try eight directions at two distances. Prefer a short leader on the
-- outside, allowing an inside label for tight chicanes and hairpins.
local directions = { {0,-1}, {1,-1}, {1,0}, {1,1}, {0,1}, {-1,1}, {-1,0}, {-1,-1} }
local function placeLabel(l, turn, ax, ay)
  local textW = G.textWidth(turn.name, l.size)
  local p = { name = turn.name, ax = ax, ay = ay, rx = math.ceil(textW / 2) + 3, ry = math.ceil(l.size * 0.65) }
  local ox, oy = ax - l.x - l.w / 2, ay - l.y - l.h / 2
  local len = math.max(1, math.sqrt(ox * ox + oy * oy))
  local score, bx, by = math.huge
  for ring = 0, 1 do
    for _, dir in ipairs(directions) do
      local dx, dy = dir[1], dir[2]
      local d = ((dx == 0 or dy == 0) and 9 or 6) + ring * l.size
      p.x = U.clamp(ax + dx * (p.rx + d), l.x + p.rx + 1, l.x + l.w - p.rx - 1)
      p.y = U.clamp(ay + dy * (p.ry + d), l.y + p.ry + 1, l.y + l.h - p.ry - 1)
      local vx, vy = p.x - ax, p.y - ay
      local dist = math.sqrt(vx * vx + vy * vy)
      local outward = (vx * ox + vy * oy) / (len * math.max(1, dist))
      local cost = dist - 12 * outward + penalty(l, p)
      if cost < score then score, bx, by = cost, p.x, p.y end
    end
    if score < 100 then break end
  end
  p.x, p.y, p.hidden = bx, by, score >= 100
  p.textX, p.textY = bx - textW / 2, by - l.size * 0.6
  return p
end

local function layout(m, x, y, w, h, size)
  local b = m.bounds
  local pad = math.ceil(size * 1.3) + 9
  local scale = math.min((w - 2 * pad) / math.max(1, b.maxX - b.minX),
    (h - 2 * pad) / math.max(1, b.maxZ - b.minZ))
  local kx, ky = scale * m.flip, -scale
  local tx = x + w / 2 - (b.minX + b.maxX) * kx / 2
  local ty = y + h / 2 - (b.minZ + b.maxZ) * ky / 2
  local function project(path)
    local points = {}
    for i = 1, path.count do
      points[i * 2 - 1], points[i * 2] = tx + path.xs[i] * kx, ty + path.zs[i] * ky
    end
    return points
  end
  local l = { x = x, y = y, w = w, h = h, kx = kx, ky = ky, tx = tx, ty = ty,
    size = size, road = project(m), turns = {} }
  for _, c in ipairs(m.corners) do
    local t = placeLabel(l, c, tx + c.apexX * kx, ty + c.apexZ * ky)
    t.path, t.count, t.color = project(c), c.count, G.severityColor[c.severity] or C.white
    l.turns[c.index] = t
  end
  return l
end

-- A small chequered timing stripe perpendicular to the track.
local function stripe(x, y, dx, dy)
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.001 then return end
  dx, dy = dx / len, dy / len
  G.line(x - dy * 6, y + dx * 6, x + dy * 6, y - dx * 6, C.ink, 6)
  for i = 0, 3 do
    local side = i % 2 == 0 and -1.5 or 1.5
    local a, b = 3 * i - 6, 3 * i - 3
    local sx, sy = x + side * dx, y + side * dy
    G.line(sx + a * dy, sy - a * dx, sx + b * dy, sy - b * dx, C.white, 3)
  end
end

-- Car coordinates are in world space. Only the player and highlighted
-- turn change every frame. Resizing either view never evicts the other.
function Map.draw(m, x, y, w, h, carX, carZ, highlight, labelSize)
  if not m or math.min(w, h) < 80 then return end
  local activeName = m.corners[highlight] and m.corners[highlight].title
  if activeName and h >= 110 then
    local size = G.fitSize(activeName,14,w-14)
    G.rect(x,y+h-23,x+w,y+h,C.cardBg,4)
    G.textCenter(activeName,size,x+w/2,y+h-21,C.yellow)
    h = h-25
  end
  local size = math.min(labelSize or 12, U.clamp(math.floor(math.min(w, h) / 18), 11, 16))
  local slot = (x == 0 and y == 0) and 1 or 2
  local l = m.layouts[slot]
  if not l or l.x ~= x or l.y ~= y or l.w ~= w or l.h ~= h or l.size ~= size then
    l = layout(m, x, y, w, h, size)
    m.layouts[slot] = l
  end

  -- On very dense tracks the active number takes priority over its neighbours.
  local active = l.turns[highlight]
  for _, t in ipairs(l.turns) do
    t.visible = t == active or (not t.hidden and not (active and active.hidden and overlap(t, active)))
    if t.visible then G.line(t.ax, t.ay, t.x, t.y, t == active and C.yellow or C.dim, 1) end
  end
  G.polyline(l.road, m.count, C.ink, 6, true)
  G.polyline(l.road, m.count, C.track, 2.5, true)
  for _, t in ipairs(l.turns) do
    G.polyline(t.path, t.count, t.color, t == active and 6 or 4, false)
  end
  stripe(l.road[1], l.road[2], m.startDX * l.kx, m.startDZ * l.ky)
  for _, t in ipairs(l.turns) do
    if t.visible then
      G.rect(t.x - t.rx, t.y - t.ry, t.x + t.rx, t.y + t.ry, t == active and C.yellow or C.ink, 3)
      G.text(t.name, size, t.textX, t.textY, t == active and C.ink or C.white)
    end
  end
  if carX and carZ then
    local px = U.clamp(l.tx + carX * l.kx, x + 7, x + w - 7)
    local py = U.clamp(l.ty + carZ * l.ky, y + 7, y + h - 7)
    G.dot(px, py, 7, C.ink)
    G.dot(px, py, 5, C.white)
    G.dot(px, py, 2, C.ink)
  end
end

return Map
