## What the Freya renderer shows of CSS.
##
## Per property, the values that reach the screen through
## `FreyaRenderer.setStyle`: a CSS value definition, and the units and hex
## colours that are read (isonim's `css/values/capabilities`). An editor uses
## the list to say which values Freya cannot show. What is missing here is
## dropped on the way, or is shown as something else than CSS says: Freya's
## `green` is CSS's `lime`, its `gray` is lighter, and a padding of one side
## becomes that of all four. A gradient is right without an angle, with a place
## for every stop and no transparency. An alpha of 1 in `rgb()` is read as 1
## of 255.

const
  opaque = "<hex-color> | black | white | red | blue | yellow | orange | " &
    "rgb( <integer [0,255]>#{3} ) | hsl( <angle [0deg,360deg]> , <percentage [0,100]>#{2} )"
  colors = opaque & " | transparent | rgb( <integer [0,255]>#{3} , <number [0,0.99]> )"
  stops = "[ [ " & opaque & " ] <percentage [0,100]> ]#{2,}"
  lengths = "<length [0,∞]>"
  boxSize = "auto | <length-percentage [0,∞]>"

const freyaCssCapabilities*: seq[tuple[property, syntax, forms: string]] = @[
  ("width", boxSize, "px"),
  ("height", boxSize, "px"),
  ("padding", lengths, "px"),
  ("background-color", colors, "#6 deg"),
  ("background", "none | " & colors & " | linear-gradient( " & stops &
    " ) | conic-gradient( " & stops & " )", "#6 deg"),
  ("color", colors, "#6 deg"),
  ("border-radius", lengths, "px"),
  ("flex-direction", "row | column", ""),
  ("align-items", "flex-start | start | center | flex-end | end", ""),
  ("justify-content", "normal | flex-start | start | center | flex-end | end | " &
    "space-between | space-around | space-evenly", ""),
  ("overflow", "visible | clip", ""),
  ("font-size", lengths, "px"),
  # Of a label's text.
  ("font-weight", "normal | bold | 100 | 200 | 300 | 400 | 500 | 600 | 700 | 800 | 900", ""),
  # Of a paragraph's text.
  ("line-height", "<number [0.01,∞]>", ""),
  ("text-align", "start | end | left | right | center | justify", "")]
