--!nonstrict
-- Starship-style pixelated segment cap/seam.
--
-- The widget opts out of the bar capsule (capsule = false) so the glyph ink
-- can form the pixelated edge over the transparent bar without a capsule box
-- behind it (and without the transparency toggle overriding its background).
--
-- With segments = "both" the cell renders a two-color seam: the glyph ink is
-- the first (previous/left) segment color and the cell fill is the second
-- (next/right) segment color. With segments = "first" or "second" the glyph is
-- painted in that segment's color over the transparent bar, forming a
-- single-color cap/edge.

local GLYPH_RIGHT = ""
local GLYPH_LEFT = ""
local FONT_SIZE = 17
local CELL_WIDTH = 21
local CELL_HEIGHT = 23

local segments = noctalia.getConfig("segments") or "both"
local glyph = noctalia.getConfig("glyph") or GLYPH_RIGHT
local fg = noctalia.getConfig("fg") or "on_surface"
local bg = noctalia.getConfig("bg") or "surface_container"

-- Match the bar's capsule opacity so the pixel caps/seams fade together with
-- the adjacent capsule segments when the transparency toggle changes it.
local barOpacity = noctalia.getSetting("bar.main.capsule_opacity")
local opacity = 1.0
if type(barOpacity) == "number" then
  opacity = math.max(0.0, math.min(1.0, barOpacity))
end

-- The glyph's ink box has a subpixel side bearing that leaves a 1-2px gap
-- between its dense edge and the adjoining segment fill. Nudge it toward that
-- segment so the pixel edge meets the fill without a vertical background line.
local nudgeX = 0.0
if glyph == GLYPH_LEFT then
  nudgeX = 1.5
elseif glyph == GLYPH_RIGHT then
  nudgeX = -1.0
end

local function render()
  local props = {
    width = CELL_WIDTH,
    height = CELL_HEIGHT,
    gap = 0,
    padding = 0,
    align = "center",
    justify = "center",
    opacity = opacity,
  }

  local glyphColor = fg
  if segments == "first" then
    glyphColor = fg
  elseif segments == "second" then
    glyphColor = bg
  else
    props.fill = bg
    glyphColor = fg
  end

  barWidget.render(ui.row(props, {
    ui.label({
      text = glyph,
      fontSize = FONT_SIZE,
      color = glyphColor,
      fontWeight = "normal",
      baseline = "inkCentered",
      translateX = nudgeX,
    }),
  }))
end

function update()
  noctalia.setUpdateInterval(60000)
  render()
end

render()
