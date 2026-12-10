## Reprobuild project file for isonim-freya.
##
## **Typed-Cross-Project-Deps rollout — a Nim CONSUMER of the isonim
## ecosystem (SC-11 develop-mode from-source sibling consumption) with a
## Rust cdylib shim, built by a cargo edge, consumed at runtime via dynlib.**
## ``isonim-freya`` provides the Nim ``RendererBackend`` bindings for the
## Freya native GUI framework. Its ``src/isonim_freya/*`` module tree is a
## Nim binding layer over a Rust ``cdylib`` (``rust/freya-nim-shim``):
## ``src/isonim_freya/bindings.nim`` declares the FFI as
## ``{.push cdecl, dynlib: "libfreya_nim_shim.so".}`` — a bare-soname
## ``dlopen`` resolved at RUNTIME (NOT at link time), so the shim only has
## to be reachable by the dynamic loader when a test binary runs. The tests
## reach it via ``LD_LIBRARY_PATH=rust/target/debug`` in the ``Justfile``;
## this recipe instead bakes an ABSOLUTE ``-Wl,-rpath,<repo>/rust/target/debug``
## into every test binary (via ``extraPassL``), so the shim ``dlopen``s from
## its rpath with no runtime env at all.
##
## **The Rust shim is a cargo build edge** (``cargo.build`` from
## ``repro_dsl_stdlib/packages/cargo``, collected into ``default``, the shape
## ``isonim-gpui/repro.nim`` uses for its shim). It builds the DEFAULT
## (no-feature) profile → ``rust/target/debug/libfreya_nim_shim.so``, which
## provides the shadow-tree + render-plan API the whole headless corpus
## exercises; the Skia/GPU ``freya-backend`` / ``freya-headless`` features are
## only needed by the display-gated GUI arm (deferred, see below). Every test
## BUILD edge runs ``after`` it and every EXECUTE edge lists the library in
## ``requiredBinaries``, so the shim is built before a test runs and a changed
## shim re-runs the tests.
##
## This used to be a PREBUILT artifact built out-of-band (``just rust-build``)
## BEFORE ``repro build``/``repro test`` -- on the stated ground that
## reprobuild had no ``cargo`` tool. It has one, and nothing in
## ``.github/workflows/ci-reprobuild.yml`` builds the shim before ``repro
## test`` runs, so in a fresh checkout every execute edge died with
## ``could not load: libfreya_nim_shim.so``.
##
## One landed workspace Nim-library producer plus its transitive platform
## seam are consumed from source at build time:
##
##   * ``isonim`` — the isomorphic reactive UI framework. The render-plan
##     integration + structural-comparison tests
##     (``import isonim/core/{signals,computation,owner}``) drive the REAL
##     isonim reactive core against ``FreyaRenderer``. Producer:
##     ``isonim/repro.nim`` → ``library isonim`` (exported path ``src``).
##   * ``nim-everywhere`` — the cross-target platform seam isonim's reactive
##     core pulls in transitively (``isonim/core/platform.nim`` does
##     ``import nim_everywhere/platform``). Producer:
##     ``nim-everywhere/repro.nim`` → ``library nim_everywhere``.
##
## The repo's own ``Justfile`` ``test-integration`` / ``test-structural``
## recipes resolve these with a hand-maintained ``--path:../isonim/src``
## flag (and the flake overrides ``isonim`` as a sibling input, which drags
## its own ``nim-everywhere`` seam in). This recipe expresses those two
## sibling dependencies the reprobuild-native way instead: ``uses:
## "<sibling>"`` names each PRODUCER project by its workspace directory
## name; reprobuild builds each from source (its ``library`` edge) and
## threads its ``src/`` root onto this repo's ``nim c --path:`` via the
## SC-11 ``nimPathDirs`` aux channel (each producer's ``library`` edge
## publishes its importable source root, and every consuming compile receives
## it as a ``--path:``) — replacing the hardcoded ``../isonim/src`` literal.
## Editing a sibling's ``src/`` invalidates + rebuilds this repo's affected
## test compiles. Mirrors the ``ngx-isonim/repro.nim`` consumer precedent
## (``uses: "isonim"`` + ``uses: "nim-everywhere"``).
##
## Both siblings are in the rollout's AVAILABLE set (each ships a landed
## ``repro.nim`` with a ``library`` export), so this is proper SC-11
## develop-mode consumption — NOT a SKIP and NOT a hardcoded path.
##
## **Third-party deps (NOT ``uses:``).** The isonim-SSR-adjacent reactive
## core transitively pulls in two status-im workspace source trees —
## ``../nim-faststreams`` (the isonim nimble ``requires "faststreams"`` dep)
## and ``../nim-stew`` — exactly as isonim's own build resolves them. These
## are THIRD-PARTY upstreams EXCLUDED from the rollout (no ``repro.nim``
## ``library`` export), so they are NOT ``uses:`` sibling-from-source edges:
## they are threaded via the edge ``paths:`` slot the way the repo's own
## build treats them (matching ``ngx-isonim/repro.nim``). If/when they land
## a ``repro.nim`` with a ``library`` export they can be promoted to
## ``uses:`` edges.
##
## A hybrid of two of Reprobuild's convention modes — Mode 1, where the
## directory layout alone is the manifest, and Mode 3, where a small curated
## ``repro.nim`` declares only what the conventions cannot infer — modelled
## on the canonical Nim-consumer recipe ``ngx-isonim/repro.nim``
## (``uses: "isonim"`` + ``uses: "nim-everywhere"``) and the leaf
## ``nim-libvterm/repro.nim``:
##
## * Declares the toolchain floor via ``uses:`` (``nim`` + the native C
##   compiler: ``clang`` on Darwin, ``gcc`` elsewhere) plus the
##   two sibling ``uses:`` edges. Mirrors the nimble file's
##   ``requires "nim >= 2.0.0"`` + ``requires "isonim >= 0.1.0"``.
## * Declares ``library isonim_freya`` — the importable ``src/`` tree (so a
##   downstream repo — e.g. ``isonim-examples`` — could consume this
##   renderer via ``uses: "isonim-freya"``). The exported path is ``src``
##   (convention default). The importable umbrella modules are
##   ``src/isonim_freya/{renderer,bindings,window}`` (consumers
##   ``import isonim_freya/renderer`` etc.).
## * Emits, per HEADLESS-runnable test file under ``tests/``, a BUILD edge
##   (``buildNimUnittest.build``) that compiles ``build/test-bin/<stem>`` and
##   an EXECUTE edge (``edge.testBinary.run``) that runs it — Reprobuild's
##   two-edge test template, which turns one test-binary build call into a
##   build edge plus a run edge. BUILD halves collect into ``test-builds``;
##   EXECUTE halves into ``test`` so ``repro build test`` / ``repro test``
##   materialise the runnable closure (each execute edge transitively depends
##   on its build edge). EVERY test binary is compiled with the absolute shim
##   rpath so it ``dlopen``s ``libfreya_nim_shim.so`` at run time.
##
## **Two path groups.**
##
##   * **Self-only group** — ``import isonim_freya/*`` only; no isonim
##     sibling. ``paths = @["src"]`` supplies ``--path:src`` (the repo's
##     ``nim.cfg`` bakes ``--path:src`` + ``--path:../isonim/src``, but the
##     engine build does not read ``nim.cfg``, so ``src`` is passed
##     explicitly and the isonim path is threaded only for the consumer
##     group). Seven files:
##       - ``test_basic``      (compile-time signature conformance + smoke)
##       - ``test_bindings``   (19 FFI binding signatures, compile-time)
##       - ``test_renderer``   (tag/style/attr mapping + callback registry)
##       - ``test_window``     (FreyaWindow lifecycle / event loop)
##       - ``test_gui``        (render-plan smoke + launch-integration suites;
##         see the ``freyaBackend`` gate note — the DEFAULT no-feature build
##         runs fully HEADLESS, no display server; only the
##         ``when defined(freyaBackend)`` arm needs a display + the Skia
##         ``freya-backend`` shim, which is DEFERRED below).
##       - ``test_no_legacy_isonim_apis`` (source gate: no retired async API
##         and no hand-written async state; reads the checkout's files)
##       - ``test_no_private_spec_refs`` (source gate: no tracked file cites
##         a private specification repository; reads the checkout's files)
##
##   * **isonim-consumer group** (SC-11) — ``import isonim/core/*`` drives
##     the real reactive core. The ``isonim/src`` + ``nim-everywhere/src``
##     roots are threaded automatically by the ``uses:`` ``nimPathDirs``
##     channel; the edge ``paths:`` adds only this repo's own ``src`` and the
##     THIRD-PARTY ``../nim-faststreams`` + ``../nim-stew`` trees. Five files:
##       - ``test_render_integration``   (Nim→FFI→Rust→render-plan pipeline)
##       - ``test_structural_comparison`` (task-manager render-plan structure)
##       - ``test_cross_renderer``        (FreyaRenderer vs MockRenderer vs
##         TerminalRenderer parity; ``import isonim/renderers/terminal_demo``.
##         Formerly BROKEN by a stale ``isonim/renderers/terminal`` import
##         after the isonim ``2b0567f`` rename; now FIXED + MODELLED — the
##         one-line import fix mirrors the sibling ``isonim-gpui`` commit
##         ``ff0b7c2``. ``terminal_demo`` still exports ``TerminalRenderer`` /
##         ``TerminalNode`` / ``textContent`` / ``fireEvent``, so every
##         ``terminal.<sym>`` qualifier is preserved via ``as terminal``.)
##       - ``test_loading_boundary_conformance`` (isonim's loading-boundary
##         suite over ``FreyaRenderer``)
##       - ``test_loading_fallback``     (the Freya ``Loading`` fallback in the
##         shadow tree and the render plan)
##
## **Per-test platform gating.** Every emitted test file compiles + runs to
## exit 0 under ``nim c`` on this Linux host — verified by a direct ``nim c
## -r`` sweep with the same paths + rpath the edges below use. The ONLY
## OS/feature conditional in the emitted corpus is ``test_gui.nim``'s
## ``when defined(freyaBackend):`` suite (a POSITIVE arm that is EXCLUDED on
## the default build — we do NOT pass ``-d:freyaBackend`` — not a gate that
## excludes the file). So there are no ``when defined(<os>)`` extraction
## gates: the emitted corpus is portable-and-runnable here and every edge is
## unconditionally in the graph.
##
## ==========================================================================
## DEFERRED / not-modelled test sets (documented, NOT deleted or weakened)
## ==========================================================================
##
## (B) **``test_gui``'s ``when defined(freyaBackend)`` GUI arm** — the
##     ``Justfile`` ``test-gui-x11`` / ``test-gui-wayland`` recipes compile
##     ``test_gui`` with ``-d:freyaBackend`` (which needs the shim rebuilt
##     ``--features freya-backend`` → Skia/GPU) and run it under a headless
##     display (Xvfb / Sway via ``scripts/{xvfb,wayland}-run-test.sh``). That
##     is a live-display + GPU-shim integration path, un-provisionable in
##     this headless sandbox, so it is DEFERRED: ``test_gui`` is emitted
##     WITHOUT ``-d:freyaBackend`` (its render-plan-smoke + launch-integration
##     suites run fully headless against the default shim), and the
##     display-gated ``freya_backend_feature_enabled`` suite is simply not
##     compiled in on this build. NOT weakened — the file's headless suites
##     all run to exit 0; only the display arm is off its environment.
##
## (C) **Rust ``cargo test`` corpus** (``rust/freya-nim-shim/tests/*.rs`` —
##     ``freya_rendering.rs``, ``test_headless_render.rs``) + the ``Justfile``
##     ``rust-test`` / ``test-gui-record`` recipes. These exercise the Rust
##     side directly; only the shim's BUILD is an edge here (see the
##     header), so the Rust unit corpus is NOT modelled as reprobuild
##     edges. Run via the repo's
##     own ``just rust-test`` in its Rust dev shell. Out of the Nim ``nim c``
##     test scope this recipe covers.
##
## **Tool provisioning.** ``defaultToolProvisioning "path"`` matches the
## canonical recipes: the nix dev shell puts ``nim`` + ``gcc`` on ``PATH``,
## so the weak-local PATH resolver is the right default. It is also required
## for the ``uses:`` declarations to resolve at all ("typed tool provisioning
## is required for uses declarations").

import std/os
import repro_project_dsl
import repro_dsl_stdlib/foreign_env

# ``ct_test_nim_unittest`` supplies the ``buildNimUnittest.build(...)``
# typed-tool used by every test BUILD edge and the ``edge.testBinary.run(...)``
# UFCS dispatch for the EXECUTE edges. It re-exports ``repro_project_dsl`` so
# the import order is unimportant. Like the other consumer sibling recipes
# this file does NOT import ``ct_test_runner_install`` (engine-coupled,
# reprobuild-internal): the execute edges route through the engine's default
# direct-binary runner (run the binary, key on exit status), which is exactly
# the exit-0 verification this corpus needs — Nim ``unittest`` prints per-suite
# results and exits non-zero on failure.
import ct_test_nim_unittest

# Absolute path to the Rust cdylib's output directory. ``currentSourcePath``
# is this ``repro.nim`` at the repo root, so ``parentDir`` is the repo root;
# joining ``rust/target/debug`` + ``absolutePath`` yields the directory that
# holds ``libfreya_nim_shim.so``. Baking this as an rpath onto every test
# binary lets the ``{.dynlib: "libfreya_nim_shim.so".}`` FFI ``dlopen`` the
# shim at run time with NO ``LD_LIBRARY_PATH`` (matching the ``Justfile``'s
# ``LD_LIBRARY_PATH=rust/target/debug`` intent, hermetically). The shim is
# built by the ``cargo.build`` edge below (see the header).
const repoRoot = currentSourcePath().parentDir()
let shimRpath = absolutePath(repoRoot / "rust" / "target" / "debug")

type
  FreyaTestSpec = object
    ## One entry per HEADLESS-runnable test file. ``source`` is the
    ## repo-relative ``.nim`` path; ``binary`` is the ``build/test-bin/<stem>``
    ## output (``<stem>.exe`` on Windows, see ``testBinaryExt``);
    ## ``consumesIsonim`` selects the isonim-consumer path group.
    source: string
    binary: string
    consumesIsonim: bool

# The test binary's file extension on the host the graph is built for.
# ``nim c --out:build/test-bin/<stem>`` writes ``<stem>.exe`` on Windows, and
# ``buildNimUnittest.build`` declares that ``.exe`` as the compile edge's
# output, but it hands the ``binary`` it was given UNCHANGED to the typed
# ``testBinary`` that ``edge.testBinary.run`` executes; its contract is that
# the caller names the runnable file. Naming ``<stem>`` here therefore made
# every Windows execute edge launch a file that does not exist
# (``CreateProcessW failed (err=2): …\build\test-bin\test_basic``). With the
# suffix in ``binary`` itself, the compile output, the typed binary and the
# executed path are the same file, and ``buildNimUnittest`` does not append a
# second ``.exe``. The nimcache directory and the action ids derive from
# ``splitFile(binary).name``, so they are identical on every host.
const testBinaryExt = when defined(windows): ".exe" else: ""

proc spec(stem: string; consumesIsonim = false): FreyaTestSpec =
  FreyaTestSpec(source: "tests/" & stem & ".nim",
    binary: "build/test-bin/" & stem & testBinaryExt,
    consumesIsonim: consumesIsonim)

# The HEADLESS native corpus. The four self-only tests + the headless
# ``test_gui`` need only ``--path:src``; the three isonim-consumer tests
# additionally get the SC-11 sibling ``src`` roots (threaded off the
# ``uses:`` edges) + the third-party faststreams/stew paths. Every entry
# compiles + runs to exit 0 under ``nim c`` on this Linux host. The
# ``-d:freyaBackend`` GUI arm and the Rust ``cargo`` corpus are DEFERRED
# per the module docstring (sets B / C); none is run off its environment
# and none is weakened. ``test_cross_renderer`` (formerly deferred as a
# stale-sibling-import bug) is now FIXED + modelled — see the consumer
# group note above (mirrors isonim-gpui ``ff0b7c2``).
const freyaTestSpecs: seq[FreyaTestSpec] = @[
  # --- Self-only group (import isonim_freya/* only) ---
  spec("test_basic"),
  spec("test_bindings"),
  spec("test_renderer"),
  spec("test_window"),
  spec("test_gui"),
  # --- isonim-consumer group (SC-11: import isonim/core/*) ---
  spec("test_render_integration", consumesIsonim = true),
  spec("test_structural_comparison", consumesIsonim = true),
  spec("test_cross_renderer", consumesIsonim = true),
  # The loading boundary (``isonim_freya/loading``): isonim's shared
  # conformance suite over ``FreyaRenderer``, and the Freya-specific fallback
  # checks (shadow-tree identity, render plan, repaint flag). Both read
  # ``isonim/core/loading`` and drive time with isonim's ``FakeAsyncContext``.
  spec("test_loading_boundary_conformance", consumesIsonim = true),
  spec("test_loading_fallback", consumesIsonim = true),
  # Source gate over the Nim files git tracks (``std`` only; lists them with
  # ``git ls-files`` and reads them from the filesystem, so it needs git but
  # neither isonim nor the shim at run time).
  spec("test_no_legacy_isonim_apis"),
  # Source gate over every file git tracks (same shape: ``std`` only, git at
  # run time, neither isonim nor the shim).
  spec("test_no_private_spec_refs"),
]

package isonim_freya:
  # ``repro exec`` (and so CI's ``dev-exec just build`` / ``just test`` in
  # ci-reprobuild.yml) runs inside the flake's dev shell, which is where
  # ``just`` and the shim's native libraries come from. Without it the
  # environment had ``nim``, ``cargo`` and ``gcc`` from ``uses:`` but no
  # ``just``. Same activation as ``isonim-gpui/repro.nim``.
  devEnv:
    when not defined(windows):
      useFlakeDevShell()

  defaultToolProvisioning "path"

  uses:
    # Toolchain floor — the PATH-resolvable binaries the build needs. ``nim``
    # compiles every test binary (the ``buildNimUnittest.build`` edges below,
    # matching the nimble file's ``requires "nim >= 2.0.0"``). Native Nim
    # selects Clang on Darwin and GCC elsewhere; declare that actual backend
    # so its identity and executable directory reach each compile action.
    "nim >=2.0"
    # ``git`` lists the tracked files for ``test_no_legacy_isonim_apis`` and
    # ``test_no_private_spec_refs``.
    "git"
    when defined(macosx):
      "clang"
    else:
      "gcc >=12"
    # ``cargo`` (+ its bundled ``rustc``) builds the ``freya-nim-shim``
    # cdylib (the ``cargo.build`` edge below).
    "cargo >=1.85"
    # ``just`` runs CI's ``just build`` / ``just test`` cross-checks
    # (ci-reprobuild.yml's ``dev-exec just ...`` steps, under ``repro exec``).
    # On Linux and macOS the flake dev shell supplies it, but ``devEnv:``
    # activates that shell only off Windows, so on Windows nothing did and
    # those steps failed with "The term 'just' is not recognized". Declaring
    # it for every OS keeps one toolchain list: path mode takes ``just``
    # from the caller's PATH and realizes the package's release archive
    # only when it is absent there; where the flake shell is active, its
    # ``just`` still comes first on ``repro exec``'s PATH.
    "just >=1"

    # The landed sibling Nim-library producers the isonim-consumer tests
    # consume from source (SC-11 develop-mode). Naming the workspace project
    # here makes reprobuild build the sibling from source (its ``library``
    # edge) and thread its ``src/`` root onto this repo's ``nim c --path:``
    # via the ``nimPathDirs`` aux channel — replacing the ``Justfile``'s
    # hardcoded ``--path:../isonim/src``. ``nim-everywhere`` is isonim's
    # transitive platform seam (``isonim/core/platform.nim`` →
    # ``import nim_everywhere/platform``). Mirrors ``ngx-isonim/repro.nim``.
    "isonim"          # library isonim
    "nim-everywhere"  # library nim_everywhere

  # Library declaration — the ``src/`` tree is importable when this package
  # is consumed via ``uses: "isonim-freya"``. The umbrella modules are
  # ``src/isonim_freya/{renderer,bindings,window}``. The exported path is
  # ``src`` (convention default).
  library isonim_freya

  build:
    # ---- Native cargo build of the freya-nim-shim cdylib ---------------
    #
    # DEFAULT (feature-less) profile: no Skia, no GPU. The cargo workspace
    # root is ``rust/Cargo.toml`` (the repo root has none), so the manifest is
    # pinned; ``rust/Cargo.lock`` is tracked, so ``locked = true`` fails fast
    # rather than silently re-resolving. The cdylib lands in
    # ``rust/target/debug/`` and is declared as the edge's output.
    const dylibName =
      when defined(windows): "freya_nim_shim.dll"
      elif defined(macosx): "libfreya_nim_shim.dylib"
      else: "libfreya_nim_shim.so"
    const shimLib = "rust/target/debug/" & dylibName
    const cargoManifest = "rust/Cargo.toml"
    const cargoLockfile = "rust/Cargo.lock"

    let shimBuild = cargo.build(
      locked = true,
      manifestPath = cargoManifest,
      actionId = "isonim-freya.cargo-build",
      extraInputs = @[
        cargoManifest, cargoLockfile,
        "rust/freya-nim-shim/Cargo.toml",
        "rust/freya-nim-shim/src",
      ],
      extraOutputs = @[shimLib])
    discard collect("default", @[shimBuild])

    # Windows has no rpath. A ``{.dynlib: "freya_nim_shim.dll".}`` import
    # is resolved by ``LoadLibrary`` with the leaf name, and the standard
    # search order looks in the directory of the loading ``.exe`` first
    # (https://learn.microsoft.com/en-us/windows/win32/dlls/dynamic-link-library-search-order).
    # The cdylib lands in ``rust/target/debug``, which is neither beside
    # ``build/test-bin/*.exe`` nor on ``PATH``, so a declared copy edge places
    # it next to the test binaries. The source is the cargo edge's declared
    # output, so the copy is keyed on the shim's content and stays cacheable.
    # This is the same mechanism reprobuild uses to stage its own runtime
    # DLLs beside its executables. Linux and macOS keep the baked rpath below.
    var shimRuntime = @[shimLib]
    var shimRuntimeAfter: seq[BuildActionDef] = @[]
    when defined(windows):
      const stagedShimLib = "build/test-bin/" & dylibName
      let stageShim = fs.copyFile(shimLib, stagedShimLib,
        after = @[shimBuild],
        actionId = "isonim-freya.stage_shim_dll")
      shimRuntime.add(stagedShimLib)
      shimRuntimeAfter.add(stageShim)

    # Two-edge test template (one test-binary build call becomes a build
    # edge plus a run edge): one compile BUILD edge + one EXECUTE edge per
    # test file. BUILD halves collect into ``test-builds`` (compile
    # verification); EXECUTE halves into ``test`` so ``repro test`` /
    # ``repro build test`` materialise the runnable closure (each execute
    # edge transitively depends on its build edge).
    #
    # ``rpathPassL`` bakes the absolute shim directory as an ``-rpath`` onto
    # every test binary so its ``{.dynlib: "libfreya_nim_shim.so".}`` FFI
    # ``dlopen``s the cargo-built cdylib at run time (no runtime
    # ``LD_LIBRARY_PATH``). ``$ORIGIN`` is not usable here (the binary lives
    # under ``build/test-bin/`` while the shim lives under ``rust/target/debug``),
    # so an absolute rpath is baked in.
    let rpathPassL = @["-Wl,-rpath," & shimRpath]

    # ``src`` roots for the two path groups. The isonim + nim-everywhere
    # ``src`` roots are NOT listed here — they are threaded by the SC-11
    # ``uses:`` ``nimPathDirs`` channel. The third-party status-im trees
    # (``../nim-faststreams`` + ``../nim-stew``) ARE listed for the consumer
    # group, exactly as isonim's own build resolves them.
    const selfPaths = @["src"]
    const isonimConsumerPaths = @["src", "../nim-faststreams", "../nim-stew"]

    var testBuildActions: seq[BuildActionDef] = @[]
    var testExecuteActions: seq[BuildActionDef] = @[]

    proc emitTest(source, binary: string; paths, extraPassL: seq[string];
                  buildActions, executeActions: var seq[BuildActionDef]) =
      let stem = splitFile(binary).name
      let edge = buildNimUnittest.build(
        source = source,
        binary = binary,
        paths = paths,
        extraPassL = extraPassL,
        after = @[shimBuild],
        actionId = "isonim-freya.test_build." & stem,
        # ``src`` + the nimble file are declared inputs so the monitor tracks
        # the transitively imported ``src/isonim_freya/**`` binding tree.
        extraInputs = @["src", "isonim_freya.nimble", shimLib])
      buildActions.add(edge.action)
      # ``registerImplicitName = false``: the BUILD edge already owns the
      # binary basename as the implicit target name; the explicit ``actionId``
      # is the execute edge's selector (two-edge shape).
      let executeEdge = edge.testBinary.run(
        actionId = "isonim-freya.test_execute." & stem,
        after = shimRuntimeAfter,
        requiredBinaries = shimRuntime,
        registerImplicitName = false)
      executeActions.add(executeEdge)

    for s in freyaTestSpecs:
      let paths = if s.consumesIsonim: isonimConsumerPaths else: selfPaths
      emitTest(s.source, s.binary, paths, rpathPassL,
        testBuildActions, testExecuteActions)

    discard collect("test", testExecuteActions)
    discard collect("test-builds", testBuildActions)
