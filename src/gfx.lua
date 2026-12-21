-- Thin drawing helpers over the CSP ui.* functions, shared by the HUD, the
-- map and the panel. Coordinates are relative to the current window.

local Sim = require('src/sim')

local G = {}

-- A small ring of reusable vec2 objects, so drawing does not create garbage.
local pool, poolIndex, POOL = {}, 0, 48
local function P(x, y)
  poolIndex = (poolIndex % POOL) + 1
  local v = pool[poolIndex]
  if not v then
    v = vec2(0, 0)
    pool[poolIndex] = v
  end
  v.x, v.y = x, y
  return v
end
G.P = P

G.colors = {
  ink = rgbm(0.035, 0.045, 0.055, 1),
  white = rgbm(0.98, 0.99, 1, 1),
  dim = rgbm(0.73, 0.77, 0.80, 1),
  faint = rgbm(0.54, 0.59, 0.64, 1),
  cardBg = rgbm(0.043, 0.054, 0.068, 0.94),
  tipBg = rgbm(0.075, 0.09, 0.11, 0.95),
  brakeBg = rgbm(0.84, 0.13, 0.07, 0.99),
  liftBg = rgbm(1, 0.72, 0.18, 0.99),
  goodBg = rgbm(0.28, 0.96, 0.72, 0.99),
  red = rgbm(1, 0.36, 0.26, 1),
  orange = rgbm(1, 0.60, 0.24, 1),
  yellow = rgbm(1, 0.84, 0.20, 1),
  green = rgbm(0.34, 0.95, 0.74, 1),
  cyan = rgbm(0.41, 0.81, 1, 1),
  track = rgbm(0.9, 0.93, 0.95, 0.78),
  barBg = rgbm(0.70, 0.80, 0.89, 0.19),
  pedalDimRed = rgbm(1, 0.34, 0.23, 0.66),
  pedalDimGreen = rgbm(0.19, 0.90, 0.64, 0.58),
  infoBg = rgbm(0.46, 0.81, 1, 0.99),
  focusBg = rgbm(0.055, 0.10, 0.14, 0.96),
}

G.severityColor = {
  hairpin = G.colors.red,
  tight = G.colors.orange,
  medium = G.colors.yellow,
  fast = G.colors.green,
  kink = G.colors.cyan,
}

function G.rect(x0, y0, x1, y1, color, rounding)
  ui.drawRectFilled(P(x0, y0), P(x1, y1), color, rounding or 0)
end

function G.line(x0, y0, x1, y1, color, thickness)
  ui.drawLine(P(x0, y0), P(x1, y1), color, thickness or 1)
end

function G.dot(x, y, radius, color)
  if Sim.has['ui.drawCircleFilled'] then
    ui.drawCircleFilled(P(x, y), radius, color, 16)
  else
    ui.drawRectFilled(P(x - radius, y - radius), P(x + radius, y + radius), color, radius)
  end
end

function G.text(str, size, x, y, color)
  ui.dwriteDrawText(str, size, P(x, y), color or G.colors.white)
end

local measureWorks = nil
function G.textWidth(str, size)
  if measureWorks ~= false and Sim.has['ui.measureDWriteText'] then
    local ok, r = pcall(ui.measureDWriteText, str, size)
    if ok and r ~= nil then
      local okX, w = pcall(function() return r.x end)
      if okX and type(w) == 'number' then
        measureWorks = true
        return w
      end
    end
    measureWorks = false
  end
  return G.guessWidth(str, size)
end

-- Rough text width for when the game cannot measure it.
function G.guessWidth(str, size)
  local wide = select(2, str:gsub('[%u%dmwMW]', ''))
  return (wide * 0.66 + (#str - wide) * 0.5) * size
end

-- The largest size up to `size` at which str fits into widthPx.
function G.fitSize(str, size, widthPx)
  local w = G.textWidth(str, size)
  if w <= widthPx or w <= 0 then return size end
  return size * widthPx / w
end

function G.textRight(str, size, xRight, y, color)
  G.text(str, size, xRight - G.textWidth(str, size), y, color)
end

function G.textCenter(str, size, xCenter, y, color)
  G.text(str, size, xCenter - G.textWidth(str, size) / 2, y, color)
end

-- An open polyline. points is a flat array { x1, y1, x2, y2, ... }.
function G.polyline(points, count, color, thickness, closed)
  if count < 2 then return end
  if Sim.has['ui.pathClear'] and Sim.has['ui.pathLineTo'] and Sim.has['ui.pathStroke'] then
    ui.pathClear()
    for i = 1, count do
      ui.pathLineTo(P(points[i * 2 - 1], points[i * 2]))
    end
    ui.pathStroke(color, closed == true, thickness or 1)
  else
    for i = 1, count - 1 do
      G.line(points[i * 2 - 1], points[i * 2], points[i * 2 + 1], points[i * 2 + 2], color, thickness)
    end
    if closed then
      G.line(points[count * 2 - 1], points[count * 2], points[1], points[2], color, thickness)
    end
  end
end

-- A constant-radius bend with a tangent arrowhead. Build the five shapes
-- once. Mirroring and scaling the points needs no trigonometry per frame.
local glyphs, arrow = {}, {}
for severity, degrees in pairs({ hairpin = 180, tight = 90, medium = 62, fast = 38, kink = 20 }) do
  local a = math.rad(degrees)
  local r = degrees == 180 and 0.22 or 0.29
  local run = degrees == 180 and 0.31 or 0.30
  local dx, dy = math.sin(a), -math.cos(a)
  local d = r * (1 - math.cos(a)) + run * dx
  local x = 0.5 - d * 0.5
  local y = degrees == 180 and 0.39 or (0.50 + math.cos(a) * 0.12)
  local pts = { x, 0.91, x, y }
  local n = math.ceil(degrees / 12)
  for i = 1, n do
    local angle = a * i / n
    pts[#pts+1], pts[#pts+2] = x + r * (1 - math.cos(angle)), y - r * math.sin(angle)
  end
  local ex, ey = x + d, y - r * dx + run * dy
  pts[#pts+1], pts[#pts+2] = ex, ey
  glyphs[severity] = { pts = pts, head = {
    ex - dx * 0.16 - dy * 0.15, ey - dy * 0.16 + dx * 0.15,
    ex + dx * 0.045, ey + dy * 0.045,
    ex - dx * 0.16 + dy * 0.15, ey - dy * 0.16 - dx * 0.15,
  } }
end

local function strokeArrow(points, x, y, size, dir, color, width)
  for i = 1, #points, 2 do
    arrow[i] = x + size * (dir == 'left' and 1 - points[i] or points[i])
    arrow[i + 1] = y + size * points[i + 1]
  end
  G.polyline(arrow, #points / 2, color, width)
  G.dot(arrow[1], arrow[2], width / 2, color)
  G.dot(arrow[#points-1], arrow[#points], width / 2, color)
end

function G.cornerArrow(x, y, size, dir, severity, color)
  local glyph = glyphs[severity] or glyphs.medium
  strokeArrow(glyph.pts, x, y, size, dir, color, size * 0.125)
  strokeArrow(glyph.head, x, y, size, dir, color, size * 0.125)
  G.dot(arrow[3], arrow[4], size * 0.0625, color)
end

-- The three raked strokes on the pit board and the driving card.
function G.mark(x, y, s, color)
  for i = 0, 2 do
    local left = x + i * 6 * s
    G.line(left, y + 10 * s, left + 4 * s, y, color, 3.5 * s)
  end
end

return G
