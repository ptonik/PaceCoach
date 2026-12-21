-- The brake bars: one on each side of the road ahead, drawn over the game so
-- they can be read without looking at them.
--   amber, filling    your brake point is coming
--   amber, emptying   braking enough: keep going until it is gone
--   red, wider        not enough: brake harder
-- CSP calls this for the whole screen ([UI_CALLBACKS] IN_GAME in manifest.ini).

local Sim = require('src/sim')
local G = require('src/gfx')
local config = require('src/config')

local Edges = { status = 'waiting for the game to draw them', bars = 0 }

local BACK = rgbm(0, 0, 0, 0.28)
local AMBER = rgbm(1, 0.62, 0.12, 0.85)
local RED = rgbm(1, 0.13, 0.07, 0.92)
local BRIGHT = rgbm(1, 0.42, 0.34, 1)

-- Where the bars go. On an ultrawide the edge of the screen is too far out
-- to notice, so the distance from the middle follows the screen's height.
function Edges.layout(W, H, spread)
  local cfg = config.edges
  local w = math.max(cfg.minWidthPx, H * cfg.widthFrac)
  local reach = math.min(H * cfg.reachFrac * (spread or 1), W / 2 - w * cfg.redWidth - cfg.marginPx)
  local top = H * cfg.topFrac
  return W / 2, reach, top, top + H * cfg.heightFrac, w
end

function Edges.draw(app)
  Edges.bars = 0
  if not app.settings.brakeBars then Edges.status = 'switched off in Settings' return end
  local W, H = Sim.screenSize()
  if not W then Edges.status = 'the screen size is not available in this CSP build' return end
  Edges.status = 'ready'
  local out = app.entry and app.entry.out
  if not out or out.phase == 'off' or not out.corner or app.state ~= 'ready' then return end
  if app.sim.paused or app.sim.replay then return end
  local mode = app.fade and app.fade:mode(app.recorder.lap, out.corner) or 'guided'
  if mode ~= 'guided' and mode ~= 'light' then return end

  local mid, reach, top, bottom, w = Edges.layout(W, H, app.settings.barSpread)
  local color = AMBER
  if out.red then
    color, w = RED, w * config.edges.redWidth
    if out.hot and app.clock * config.edges.pulseHz % 1 < 0.5 then color = BRIGHT end
  end
  local level = bottom - (bottom - top) * out.fill
  for side = -1, 1, 2 do
    local x = mid + side * reach
    local x0, x1 = math.min(x, x + side * w), math.max(x, x + side * w)
    G.rect(x0, top, x1, bottom, BACK, w * 0.4)
    if bottom - level > 1 then G.rect(x0, level, x1, bottom, color, w * 0.4) end
    Edges.bars = Edges.bars + 1
  end
  Edges.status = 'drawing'
end

return Edges
