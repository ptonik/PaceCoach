-- Pit board with a narrow window, missing optional APIs and partial history.
-- Run with luajit tests/independence_board.lua from the repository root.
package.path = './?.lua;./tests/?.lua;' .. package.path
local Fake, Synth = require('fake_game'), require('synth')
local track = require('src/track').build(Synth.line(Synth.rectangle(), 1000),
  { cfg = require('src/config').track, leftSign = 1 })
local rows, modes = {}, { 'guided', 'light', 'route', 'solo', 'memory' }
local qualities = { 'clean', 'traffic', 'skip', 'invalid' }
for i = 1, 60 do
  rows[i] = { help = modes[(i % 5) + 1], quality = qualities[(i % 4) + 1], timeMs = 82000 + i }
end

for _, remove in ipairs({ {}, { 'ui.drawCircleFilled', 'ui.measureDWriteText' }, { 'ui.getCursor', 'ui.offsetCursorY' } }) do
  Fake.unload()
  local st = Fake.install({ track = track, remove = remove })
  assert(require('src/sim').selfTest())
  local G, board = require('src/gfx'), require('src/independence')
  local boxes = {}
  local draw = ui.dwriteDrawText
  ui.dwriteDrawText = function(text, size, p, color)
    local right = p.x + G.textWidth(text, size)
    assert(p.x >= 8 and right <= st.window.x - 19, 'out of bounds: ' .. text)
    local bottom = p.y + size * 1.15
    for _, box in ipairs(boxes) do
      assert(p.x >= box.right or right <= box.x or p.y >= box.bottom or bottom <= box.y,
        'overlap: ' .. text .. ' with ' .. box.text)
    end
    boxes[#boxes+1] = { text = text, x = p.x, y = p.y, right = right, bottom = bottom }
    draw(text, size, p, color)
  end
  local s = { reason = 'Two clean laps in a row. Try a lap with only direction calls to test your memory.',
    mode = 'light', next = 'route', rows = {}, stats = {} }
  local app = { support = s }
  local function render()
    st.texts, boxes = {}, {}
    board.draw(app, st.window.x)
    local content = table.concat(st.texts, ' ')
    st.texts, boxes = {}, {}
    board.summary(app, st.window.x)
    assert(#st.texts > 0)
    return content
  end
  for _, width in ipairs({ 280, 348, 420, 560, 900 }) do
    st.window.x = width
    s.rows, s.stats = {}, {}
    local empty = render()
    assert(empty:find('0 / 3 laps', 1, true) and not empty:find('faster'))
    s.rows = rows
    s.stats = { soloMs = 81000, previousMs = 82000, guidedMs = 80500, spreadMs = 200,
      previousSpreadMs = 500, clean = 7, attempts = 10, soloN = 9, guidedN = 5 }
    for _, mode in ipairs(modes) do
      s.mode = mode
      local full = render()
      for _, phrase in ipairs({ '1:21.000', '1.000 s faster', '0.500 s slower',
          '0.300 s tighter', '7 / 10', 'excluded' }) do
        assert(full:find(phrase, 1, true), full)
      end
    end
    s.stats.previousMs, s.stats.soloMs, s.stats.spreadMs = 80000, 80080, 0
    assert(render():find('Steady'))
    s.stats.soloMs = 79920
    assert(render():find('Steady'))
    s.stats.soloMs = 79919
    assert(render():find('0.081 s faster', 1, true))
  end
end
print('Progress board passed at five widths with partial history, timing boundaries and text fallback.')
