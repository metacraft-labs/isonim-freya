## The Freya `Loading` component's fallback, as the shim's shadow tree, the
## render plan and the window see it.
##
## The conformance suite (`tests/test_loading_boundary_conformance.nim`)
## checks what every renderer's boundary shows, by text. This suite checks
## what is particular to Freya, by node identity in the Rust shim's shadow
## tree and by the render plan the Freya backend draws from it:
##
## - the fallback is a real shim element in the boundary's place among its
##   siblings, and it leaves the tree (detached, its parent cleared) when the
##   content shows;
## - the content is built once, behind the fallback, and the element that
##   shows when the value answers is that same shim node;
## - the render plan built from the tree carries the fallback while the value
##   loads and the content once it answers, in the same place;
## - showing the content asks the window for a repaint, and a wait that
##   changes nothing in the tree asks for none;
## - a fallback that is no longer shown is disposed: a signal it read no
##   longer writes to its element;
## - the boundary works under the Freya reactive root (`renderFreya`), and
##   once that root is disposed a late answer writes nothing to the tree.
##
## MOCK POLICY: no mocks of the renderer. Every element is created through
## `FreyaRenderer`, i.e. through the real `freya_*` FFI into the Rust shim
## (`libfreya_nim_shim`), and the assertions read the shim's tree back
## (`nthChild`, `parentNode`, `sameNode`, `nodeId`, `childCount`,
## `textContent`, `renderPlanJson`) and the shim's repaint flag
## (`repaintPending`). The one stand-in is the service behind the async
## value, `LatencyService`: a stream that answers each question after a
## fixed latency on the nim-everywhere clock, so the test, through
## `FakeAsyncContext`, chooses when each value answers. The async value, the
## reactive core and the boundary are the real ones.
##
## PREREQUISITE — LOUD, NOT SKIPPED: the Rust shim must be built
## (`just rust-build`); without it the binary dies with "could not load:
## libfreya_nim_shim.so" before the first case, as every shim suite here does.

import std/[json, unittest]

import nim_everywhere
import nim_everywhere/async_compat

import isonim/core/[signals, owner, computation]
import isonim/services/[async_value, streams]

import isonim_freya/[bindings, renderer, window, reactive_root, loading]

type
  LatencyService = ref object
    ## Answers each question with `"answer:<question>"` after `latencyMs` on
    ## the fake clock, then finishes.
    latencyMs: int

proc ask(svc: LatencyService; question: string): ServiceStream[string] =
  let latency = svc.latencyMs
  newServiceStream[string](proc(e: StreamEmitter[string]) =
    var timer: TimerHandle
    e.onCancel(proc() =
      if timer != nil:
        cancelTimer(timer)
        timer = nil)
    timer = scheduleAt(latency, proc() =
      timer = nil
      if not e.isActive: return
      e.emit("answer:" & question)
      e.finish()))

proc valueOf(svc: LatencyService; input: proc(): string): AsyncValue[string] =
  createAsyncStream[string, string, string](input,
    proc(question: string): ServiceStream[string] = svc.ask(question),
    proc(question: string): string = "",
    proc(acc: var string; chunk: string) = acc = chunk)

proc step(ctx: FakeAsyncContext; ms: int) =
  ## Advance the fake clock one millisecond at a time, running what is due.
  for _ in 0 ..< ms:
    ctx.advance(1)
    ctx.runPending()
    drainPlatformCallbacks()
    ctx.runPending()

proc label(r: FreyaRenderer; text: string): FreyaElement =
  result = r.createElement("span")
  r.setTextContent(result, text)

proc bound(r: FreyaRenderer; read: proc(): string): FreyaElement =
  ## An element whose text follows `read`, as a View's text binding does.
  let node = r.createElement("span")
  createRenderEffect proc() =
    r.setTextContent(node, read())
  node

proc planOf(node: FreyaElement): JsonNode =
  ## The render plan the Freya backend would draw for `node`'s subtree.
  parseJson(renderPlanJson(node))

suite "Freya Loading: the fallback in the shim's shadow tree":
  setup:
    freya_reset_tree()
    resetCallbacks()
    let r = FreyaRenderer()
    let ctx = newFakeAsyncContext()
    ctx.install()
    let svc = LatencyService(latencyMs: 10)

  teardown:
    ctx.uninstall()

  test "the fallback is a shim element in the boundary's place, and leaves when the content shows":
    let parent = r.createElement("div")
    let av = svc.valueOf(proc(): string = "a")
    var fallbackNode, contentNode: FreyaElement
    var stop: proc()
    createRoot proc(d: proc()) =
      stop = d
      r.appendChild(parent, r.label("<"))
      r.Loading(parent,
        proc(): FreyaElement =
          contentNode = r.bound(proc(): string = av.read)
          contentNode,
        proc(): FreyaElement =
          fallbackNode = r.label("loading")
          fallbackNode)
      r.appendChild(parent, r.label(">"))
    check childCount(parent) == 3
    check sameNode(nthChild(parent, 1), fallbackNode)
    check sameNode(r.parentNode(fallbackNode), parent)
    # Built, but not in the tree while the fallback shows.
    check contentNode != nil
    check r.parentNode(contentNode) == nil
    check textContent(parent) == "<loading>"
    ctx.step(10)
    check childCount(parent) == 3
    check sameNode(nthChild(parent, 1), contentNode)
    check sameNode(r.parentNode(contentNode), parent)
    check r.parentNode(fallbackNode) == nil
    check textContent(parent) == "<answer:a>"
    stop()
    av.dispose()

  test "the content that shows is the node built behind the fallback":
    let parent = r.createElement("div")
    let av = svc.valueOf(proc(): string = "a")
    var bodies = 0
    var contentId: uint64
    var stop: proc()
    createRoot proc(d: proc()) =
      stop = d
      r.Loading(parent,
        proc(): FreyaElement =
          inc bodies
          let box = r.createElement("div")
          r.appendChild(box, r.bound(proc(): string = av.read))
          contentId = nodeId(box)
          box,
        proc(): FreyaElement = r.label("loading"))
    check bodies == 1
    check contentId != 0'u64
    check nodeId(nthChild(parent, 0)) != contentId
    ctx.step(10)
    check bodies == 1
    check childCount(parent) == 1
    check nodeId(nthChild(parent, 0)) == contentId
    check textContent(parent) == "answer:a"
    stop()
    av.dispose()

  test "the render plan carries the fallback, then the content, in the boundary's place":
    let parent = r.createElement("div")
    let av = svc.valueOf(proc(): string = "a")
    var stop: proc()
    createRoot proc(d: proc()) =
      stop = d
      r.appendChild(parent, r.label("title"))
      r.Loading(parent,
        proc(): FreyaElement = r.bound(proc(): string = av.read),
        proc(): FreyaElement = r.label("loading"))
    check verifyRenderPlan(parent)
    var plan = planOf(parent)
    check plan["children"].len == 2
    check plan["children"][0]["text"].getStr == "title"
    check plan["children"][1]["kind"].getStr == "Label"
    check plan["children"][1]["text"].getStr == "loading"
    ctx.step(10)
    check verifyRenderPlan(parent)
    plan = planOf(parent)
    check plan["children"].len == 2
    check plan["children"][0]["text"].getStr == "title"
    check plan["children"][1]["kind"].getStr == "Label"
    check plan["children"][1]["text"].getStr == "answer:a"
    stop()
    av.dispose()

  test "showing the content asks the window for a repaint, a wait asks for none":
    let parent = r.createElement("div")
    let av = svc.valueOf(proc(): string = "a")
    var stop: proc()
    createRoot proc(d: proc()) =
      stop = d
      r.Loading(parent,
        proc(): FreyaElement = r.bound(proc(): string = av.read),
        proc(): FreyaElement = r.label("loading"))
    discard repaintPending()   # clear what building the tree asked for
    ctx.step(5)
    # Half way: still waiting, nothing on screen changed.
    check repaintPending() == false
    ctx.step(5)
    check repaintPending() == true
    check textContent(parent) == "answer:a"
    stop()
    av.dispose()

  test "a fallback no longer shown is disposed, and writes nothing":
    let parent = r.createElement("div")
    let av = svc.valueOf(proc(): string = "a")
    let dots = createSignal(".")
    var fallbackNode: FreyaElement
    var stop: proc()
    createRoot proc(d: proc()) =
      stop = d
      r.Loading(parent,
        proc(): FreyaElement = r.bound(proc(): string = av.read),
        proc(): FreyaElement =
          fallbackNode = r.bound(proc(): string = "loading" & dots.val)
          fallbackNode)
    check textContent(parent) == "loading."
    dots.val = ".."
    check textContent(parent) == "loading.."
    ctx.step(10)
    check textContent(parent) == "answer:a"
    dots.val = "..."
    check textContent(fallbackNode) == "loading.."
    stop()
    av.dispose()

  test "under the Freya reactive root, and nothing written after it is disposed":
    let host = r.createElement("div")
    let q = createSignal("a")
    let av = svc.valueOf(proc(): string = q.val)
    let handle = renderFreya(r, host,
      NativeRootAccessor[FreyaElement](proc(): FreyaElement =
        let root = r.createElement("div")
        r.Loading(root,
          proc(): FreyaElement = r.bound(proc(): string = av.read),
          proc(): FreyaElement = r.label("loading"))
        root))
    check childCount(host) == 1
    check textContent(host) == "loading"
    ctx.step(10)
    check textContent(host) == "answer:a"
    let root = nthChild(host, 0)
    handle.dispose()
    q.val = "b"
    ctx.step(10)
    check av.ready
    check textContent(root) == "answer:a"
    av.dispose()
