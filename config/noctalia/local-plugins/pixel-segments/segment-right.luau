--!nonstrict
local renderer = require("./render.luau")

local GLYPH = ""

-- The glyph's ink box has a subpixel side bearing that leaves a 1-2px gap
-- between its dense edge and the adjoining segment fill. Nudge it toward that
-- segment so the pixel edge meets the fill without a vertical background line.
local NUDGE_X = -1.0

local function draw()
  renderer.render(GLYPH, NUDGE_X)
end

function update()
  noctalia.setUpdateInterval(60000)
  draw()
end

draw()
