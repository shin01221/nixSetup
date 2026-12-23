--!nonstrict
-- Shared renderer for the pixelated segment entries.
--
-- The plugin renders a capless bar cell: the glyph ink forms the pixelated
-- edge over the transparent bar without a capsule box behind it (and without
-- the transparency toggle overriding its background).
--
-- With segments = "both" the cell renders a two-color seam: the glyph ink is
-- the first (previous/left) segment color and the cell fill is the second
-- (next/right) segment color. With segments = "first" or "second" the glyph is
-- painted in that segment's color over the transparent bar, forming a
-- single-color cap/edge.

local M = {}

local FONT_SIZE = 17
local CELL_WIDTH = 21
local CELL_HEIGHT = 23

function M.render(glyph, nudgeX)
  local segments = noctalia.getConfig("segments") or "both"
  local fg = noctalia.getConfig("fg") or "on_surface"
  local bg = noctalia.getConfig("bg") or "surface_container"

  -- Match the bar's capsule opacity so the pixel caps/seams fade together with
  -- the adjacent capsule segments when the transparency toggle changes it.
  local barOpacity = noctalia.getSetting("bar.main.capsule_opacity")
  local opacity = 1.0
  if type(barOpacity) == "number" then
    opacity = math.max(0.0, math.min(1.0, barOpacity))
  end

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
  if segments == "second" then
    glyphColor = bg
  elseif segments == "both" then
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

return M
