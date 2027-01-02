## What the Freya renderer says it shows of CSS is what its pixels show.
##
## Each sample goes through `setStyle`, as a component's styles do, and Freya
## draws the tree into a pixel buffer. It is compared with the same tree
## without the style.
##
## Needs the shim built with `--features freya-headless`.

import std/unittest
import isonim/css/values/capabilities
import isonim_freya/bindings
import isonim_freya/css_capabilities
import isonim_freya/renderer

type Effect = enum
  shown     ## The pixels change.
  same      ## It is shown, and it is what the pixels show without it.
  dropped   ## The pixels do not change; or Freya, built for debugging, gives
            ## up on the frame.
  byFont    ## It is shown where the font has a face for it.
  wrong     ## The pixels change to something else than CSS says.

proc allSamples(): seq[(string, string, Effect)] =
  result = @[
  ("width", "40px", shown), ("width", "50%", shown), ("width", "auto", same),
  ("width", "4em", dropped), ("width", "calc(50px + 10%)", wrong),
  ("width", "fit-content", dropped),
  ("height", "25px", shown), ("height", "50%", shown), ("height", "auto", same),
  ("height", "50vh", dropped),
  ("padding", "8px", shown), ("padding", "0", same), ("padding", "8px 4px", dropped),
  ("padding", "1em", dropped), ("padding-top", "8px", wrong),
  ("margin", "8px", dropped), ("margin-left", "8px", dropped),
  ("background-image", "linear-gradient(red, blue)", dropped),
  ("border-radius", "12px", shown), ("border-radius", "50%", dropped),
  ("border-radius", "4px 8px", dropped),
  ("flex-direction", "row", shown), ("flex-direction", "column", same),
  ("flex-direction", "row-reverse", wrong),
  ("align-items", "center", shown), ("align-items", "flex-end", shown),
  ("align-items", "end", shown), ("align-items", "flex-start", same),
  ("align-items", "start", same), ("align-items", "stretch", dropped),
  ("justify-content", "center", shown), ("justify-content", "flex-end", shown),
  ("justify-content", "end", shown), ("justify-content", "space-between", shown),
  ("justify-content", "space-around", shown), ("justify-content", "space-evenly", shown),
  ("justify-content", "flex-start", same), ("justify-content", "start", same),
  ("justify-content", "normal", same),
  ("overflow", "visible", shown), ("overflow", "clip", same),
  ("overflow", "hidden", wrong),
  ("font-size", "24px", shown), ("font-size", "2em", dropped),
  ("font-size", "large", dropped),
  ("font-weight", "bold", shown), ("font-weight", "normal", same),
  ("font-weight", "450", dropped), ("font-style", "italic", dropped),
  ("line-height", "3", shown), ("line-height", "30px", wrong),
  ("line-height", "0", wrong),
  ("text-align", "end", shown), ("text-align", "right", shown),
  ("text-align", "center", shown), ("text-align", "start", same),
  ("text-align", "left", same), ("text-align", "justify", shown),
  ("border", "2px solid red", dropped), ("box-shadow", "0 2px 4px red", dropped),
  ("opacity", "0.5", dropped), ("gap", "8px", dropped), ("min-width", "150px", dropped),
  ("max-width", "20px", dropped), ("letter-spacing", "4px", dropped),
  ("display", "none", dropped), ("position", "absolute", dropped)]
  for property in ["background-color", "background", "color"]:
    for value in ["#ff8800", "red", "blue", "yellow", "orange", "rgb(1, 2, 3)",
        "hsl(120deg, 50%, 50%)", "rgb(255, 0, 0, 0.5)"]:
      result.add (property, value, shown)
    for value in ["black", "white", "transparent"]:
      # Text is black where nothing is said, and the page is white.
      result.add (property, value,
        if (property == "color") == (value == "black"): same else: shown)
    for value in ["#f80", "#ff880080", "rgb(1 2 3)", "teal", "hsl(120, 50%, 50%)", "RED"]:
      result.add (property, value, dropped)
    for value in ["green", "gray", "hsl(480deg, 100%, 50%)", "rgb(255, 0, 0, 1)"]:
      result.add (property, value, wrong)
  result.add [("background", "url(a.png)", dropped), ("background", "none", same),
    ("background", "linear-gradient(red 0%, blue 100%)", shown),
    ("background", "conic-gradient(red 0%, blue 100%)", shown),
    ("background", "linear-gradient(red, blue)", dropped),
    ("background", "linear-gradient(red 0%, transparent 100%)", wrong),
    ("background", "linear-gradient(90deg, red 0%, blue 100%)", wrong),
    ("background-image", "linear-gradient(red, blue)", dropped)]
  for weight in ["100", "200", "300", "500", "600", "700", "800", "900"]:
    result.add ("font-weight", weight, byFont)
  result.add ("font-weight", "400", same)

let samples = allSamples()

const
  size = 200
  ofBox = ["width", "height", "padding", "padding-top", "margin", "margin-left",
    "background-color", "background", "background-image", "border-radius",
    "flex-direction", "align-items", "justify-content", "overflow", "border",
    "box-shadow", "opacity", "gap", "min-width", "max-width", "display", "position"]
  ofParagraph = ["line-height", "text-align"]

proc pixels(root: FreyaElement): string =
  freya_set_root_element(root)
  # A frame of another size first: a new size is drawn from the tree anew.
  for side in [8, size]:
    var data: ptr uint8
    var length: csize_t
    if freya_render_to_pixels(cuint(side), cuint(side), 1.0,
        addr data, addr length) != 0: return ""
    result = newString(int(length))
    copyMem(addr result[0], data, result.len)
    freya_free_pixels(data, length)

proc drawn(target, property, value: string): string =
  ## A box with two children, one wider than it, a label and a paragraph.
  ## ``target`` has the style.
  freya_reset_tree()
  let r = FreyaRenderer()
  proc add(parent: FreyaElement; tag: string;
      styles: openArray[(string, string)]; text = ""): FreyaElement =
    result = r.createElement(tag)
    for (name, given) in styles:
      if target == tag and (name == property or property == "background" and
          name == "background-color"): continue
      r.setStyle(result, name, given)
    if target == tag and value.len > 0: r.setStyle(result, property, value)
    if text.len > 0: r.setTextContent(result, text)
    r.appendChild(parent, result)
  let root = r.createElement("root")
  r.setStyle(root, "width", "100%")
  r.setStyle(root, "height", "100%")
  let box = root.add("section", [("width", "100px"), ("height", "60px"),
    ("background-color", "#dddddd")])
  for (color, width) in [("#3366cc", "30px"), ("#cc3366", "140px")]:
    let child = r.createElement("div")
    r.setStyle(child, "width", width)
    r.setStyle(child, "height", "10px")
    r.setStyle(child, "background-color", color)
    r.appendChild(box, child)
  discard root.add("label", [], "A label")
  discard root.add("paragraph", [], "A paragraph of text that takes some lines " &
    "of the page it stands on, one under another")
  pixels(root)

proc targetOf(property: string): string =
  if property in ofBox: "section"
  elif property in ofParagraph: "paragraph"
  else: "label"

suite "What the Freya renderer shows of CSS":
  for (property, value, effect) in samples:
    test property & ": " & value:
      check freyaCssCapabilities.showsCssValue(property, value) == (effect notin {dropped, wrong})
      let plain = drawn(targetOf(property), property, "")
      let pixels = drawn(targetOf(property), property, value)
      check plain.len > 0
      if effect == dropped: check pixels.len == 0 or pixels == plain
      else:
        check pixels.len > 0
        if effect != byFont: check (pixels == plain) == (effect == same)

  test "two ways to write a colour look the same":
    for (value, hex) in [("red", "#ff0000"), ("blue", "#0000ff"), ("yellow", "#ffff00"),
        ("orange", "#ffa500"), ("black", "#000000"), ("white", "#ffffff"),
        ("rgb(1, 2, 3)", "#010203"), ("hsl(120deg, 100%, 50%)", "#00ff00"),
        ("hsl(360deg, 100%, 50%)", "#ff0000"), ("hsl(0deg, 0%, 0%)", "#000000")]:
      for property in ["background-color", "background", "color"]:
        checkpoint property & ": " & value
        check drawn(targetOf(property), property, value) ==
          drawn(targetOf(property), property, hex)

  test "the colours and the children are where CSS puts them":
    proc place(pixels, color: string): (int, int) =
      ## The left and the top of what has the colour.
      result = (size, size)
      for at in 0 ..< size * size:
        if pixels[at * 4 ..< at * 4 + 3] == color:
          result = (min(result[0], at mod size), min(result[1], at div size))
    const
      first = "\x33\x66\xcc"
      second = "\xcc\x33\x66"
    # The box is 100 by 60. The first child is 30 by 10, the second 140 by 10.
    for (property, value, color, left, top) in [
        ("align-items", "start", first, 0, 0), ("align-items", "center", first, 35, 0),
        ("align-items", "flex-end", first, 70, 0), ("align-items", "end", first, 70, 0),
        ("justify-content", "start", second, 0, 10), ("justify-content", "center", first, 0, 20),
        ("justify-content", "flex-end", first, 0, 40), ("justify-content", "end", first, 0, 40),
        ("justify-content", "space-between", second, 0, 50),
        ("justify-content", "space-around", first, 0, 10),
        ("justify-content", "space-evenly", second, 0, 37),
        ("flex-direction", "row", second, 30, 0), ("padding", "8px", first, 8, 8)]:
      checkpoint property & ": " & value
      check drawn("section", property, value).place(color) == (left, top)

  test "the list can be read":
    check cssCapabilityProblems(freyaCssCapabilities).len == 0

  test "every part of the list has a sample":
    var tried: seq[tuple[property, value: string]]
    for (property, value, effect) in samples:
      if effect notin {dropped, wrong}: tried.add (property, value)
    check freyaCssCapabilities.cssCapabilitiesWithoutSample(tried).len == 0
