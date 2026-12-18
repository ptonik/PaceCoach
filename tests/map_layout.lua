-- Exercise the floating and pit maps with and without optional drawing APIs.
--   luajit tests/map_layout.lua
local here = (arg and arg[0] or ''):match('^(.*)/[^/]*$') or '.'
package.path = here .. '/../?.lua;' .. here .. '/?.lua;' .. package.path

local Fake, Synth = require('fake_game'), require('synth')
local Track, cfg = require('src/track'), require('src/config').track
local points = Synth.line(Synth.rectangle(), 1000)
local optional = { 'ui.drawCircleFilled', 'ui.pathClear', 'ui.pathLineTo', 'ui.pathStroke', 'ui.measureDWriteText' }

local function checkLayout(l, highlight, expected)
  local visible = 0
  assert(l.turns[highlight].visible, 'the highlighted number must always be visible')
  for i, t in ipairs(l.turns) do
    if t.visible then
      visible = visible + 1
      assert(t.x - t.rx >= l.x and t.x + t.rx <= l.x + l.w, 'label clips horizontally')
      assert(t.y - t.ry >= l.y and t.y + t.ry <= l.y + l.h, 'label clips vertically')
      for j = 1, i - 1 do
        local other = l.turns[j]
        assert(not other.visible or math.abs(t.x - other.x) >= t.rx + other.rx
          or math.abs(t.y - other.y) >= t.ry + other.ry, 'overlapping turn numbers')
      end
    end
  end
  if expected then assert(visible == expected, 'missing a turn on the seven-corner circuit') end
end

for _, sign in ipairs({ 1, -1 }) do
  Fake.unload()
  local world = Track.build(points, { cfg = cfg, leftSign = sign })
  Fake.install({ track = world, remove = sign < 0 and optional or nil })
  assert(require('src/sim').selfTest())
  local Map = require('src/map')
  local m = Map.prepare(world)
  for _, size in ipairs({ 160, 240, 280, 320 }) do
    Map.draw(m, 0, 0, size, size, 0, 0, 3, 13)
    local floating = m.layouts[1]
    checkLayout(floating, 3, 7)
    Map.draw(m, 8, 40, 440, 270, nil, nil, 4, 12)
    checkLayout(m.layouts[2], 4, 7)
    Map.draw(m, 0, 0, size, size, -1e5, 1e5, 5, 13)
    assert(m.layouts[1] == floating, 'moving the car or drawing the panel rebuilt the map')
    checkLayout(floating, 5, 7)
  end

  -- Stress a very tight cluster. The active corner must take precedence.
  for i = 8, 25 do
    local c = world.corners[4]
    world.corners[i] = { index = i, name = 'T' .. i, severity = c.severity,
      startCell = c.startCell, apexCell = c.apexCell, endCell = c.endCell }
  end
  m = Map.prepare(world)
  for i = 1, #world.corners do
    Map.draw(m, 0, 0, 160, 160, nil, nil, i, 13)
    checkLayout(m.layouts[1], i)
  end
end
print('Map layout passed at four sizes, both orientations and with optional drawing APIs missing.')
