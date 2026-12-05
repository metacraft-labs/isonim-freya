## isonim_freya/loading.nim — the loading boundary for `FreyaRenderer`.
##
## The renderer's `Loading` component: a thin wrapper over
## `isonim/core/loading`, which holds the logic every renderer shares (when
## the fallback shows, when the content comes back, where a failure goes;
## see its module documentation). This module only says where the shown node
## goes: in the boundary's place under `parent` in the shim's shadow tree,
## through `placeIn`, which uses the renderer's own `appendChild`,
## `insertBefore` and `removeChild`. A removed node is only detached from its
## parent in the shadow tree, never destroyed, so the content built behind a
## fallback is the same element when it shows again, and the render plan the
## Freya backend draws follows the tree.
##
## Node identity: `placeIn` compares the handles it was given (`==` on the
## pointer). That is sound here because the boundary only ever hands it the
## handles `body` and `fallback` returned; it never reads one back from the
## shim (`nthChild`, `parentNode` and `firstChild` mint a fresh handle for the
## same node, which is why the renderer's own code compares with `sameNode`).
##
## Imported on its own, so an application that does not use a loading
## boundary does not carry it. There is no server rendering or hydration in
## this renderer, so nothing here takes a hydration key.

import isonim/core/loading
import isonim_freya/renderer

export loading

proc Loading*(r: FreyaRenderer; parent: FreyaElement;
              body: proc(): FreyaElement; fallback: proc(): FreyaElement) =
  ## A loading boundary appended to `parent`: shows `fallback` while a read
  ## under `body` waits for a value (an async value's `read` while it is
  ## loading), and `body`'s content otherwise; a new question for an answer
  ## already shown keeps the content. A failure read under it goes to the
  ## enclosing error boundary. Call it under an owner (a component's root);
  ## it ends with it, after which it writes nothing to the tree. Not yet a
  ## stable API.
  loadingBoundary(body, fallback, placeIn(r, parent))
