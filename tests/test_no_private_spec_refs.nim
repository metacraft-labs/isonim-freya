## No file in this repository points its reader at a private document.
##
## WHY. This repository is public. A comment, recipe or workflow that sends
## the reader to a document they cannot open explains nothing to them, and a
## path into a private repository leaks how that repository is laid out. The
## rule for public files is: explain the concept in place, or link a public
## equivalent; never cite the private document.
##
## WHAT THIS CHECKS, over every text file git tracks (a file holding a NUL
## byte is treated as binary and skipped). It matches SHAPES, never a list of
## names, so it also catches a repository or document nobody thought to list:
##   1. a repository name of the project-management or specification kind:
##      a lowercase hyphenated name whose last segment is one of `RepoKinds`;
##   2. a path into a milestone plan: a `MilestoneDir` directory, or a file
##      whose name carries `MilestoneDir` as an inner extension;
##   3. a design document cited by name: a Title-Case-Hyphenated name
##      (two or more capitalised words joined by `-`) followed by `.md`, or
##      followed by a section sign, with or without backticks between.
## The fixtures below are assembled from the same pieces at run time, so this
## file never contains a string it looks for and is not excluded from its own
## scan.
##
## WHY THE GATE CANNOT PASS VACUOUSLY. Every detector is first run against
## planted lines that use made-up names of the right shape and must be caught,
## and against near-misses that must not be. The scan then asserts the scope it
## read: enough files, including the ones that used to carry such citations.
##
## WHICH FILES. The scan reads what `git ls-files` lists, not every file under
## the checkout: CI clones sibling repositories into the workspace, and those
## are neither this repository's text nor its responsibility. If git cannot
## list the files, the gate fails rather than falling back to a directory walk.
##
## NO MOCKS: the real files of this checkout and the real `git ls-files`. It
## does not load the Rust shim or need any sibling repository.

import std/[os, osproc, strutils, unittest]

const RepoRoot = currentSourcePath().parentDir.parentDir
  ## `tests/<this file>` -> the checkout root.

const
  Dash = '-'
  RepoKinds = ["pm", "specs"]
    ## Last segment of a project-management or specification repository name.
  MilestoneDir = "milestones"
  Section = "\xC2\xA7"
    ## The section sign, UTF-8 encoded.

proc isLowerWord(c: char): bool = c in {'a'..'z', '0'..'9'}
proc isWordChar(c: char): bool = c.isAlphaNumeric or c == '_'

proc repoNameRef(line: string): bool =
  ## `<lowercase-hyphenated>-<kind>` as a whole word, where the segment just
  ## before the kind holds at least one letter (so a clock time is not one).
  for kind in RepoKinds:
    let needle = Dash & kind
    var at = line.find(needle)
    while at >= 0:
      let after = at + needle.len
      if after >= line.len or not line[after].isWordChar:
        var b = at
        var letters = 0
        while b > 0 and line[b - 1].isLowerWord:
          dec b
          if line[b] in {'a'..'z'}: inc letters
        let starts = b == 0 or not (line[b - 1].isWordChar)
        if at - b >= 2 and letters > 0 and
            (starts or line[b - 1] == Dash):
          return true
      at = line.find(needle, at + 1)

proc milestoneRef(line: string): bool =
  (MilestoneDir & "/") in line or ("." & MilestoneDir & ".") in line

proc titleCaseRunEnd(line: string; start: int): int =
  ## When a Title-Case-Hyphenated name (two or more words, each a capital
  ## followed by one or more letters or digits) starts at `start`, the index
  ## just past it; otherwise -1.
  var i = start
  var words = 0
  while true:
    if i >= line.len or line[i] notin {'A'..'Z'}: break
    var j = i + 1
    while j < line.len and line[j] in {'a'..'z', 'A'..'Z', '0'..'9'}: inc j
    if j - i < 2: break
    inc words
    i = j
    if i < line.len - 1 and line[i] == Dash and line[i + 1] in {'A'..'Z'}:
      inc i
    else:
      break
  if words >= 2: i else: -1

proc specDocRef(line: string): bool =
  ## A Title-Case-Hyphenated document name followed by `.md`, or by a section
  ## sign (backticks and spaces between are allowed).
  for start in 0 ..< line.len:
    if start > 0 and (line[start - 1].isWordChar or line[start - 1] == Dash):
      continue
    let e = titleCaseRunEnd(line, start)
    if e < 0: continue
    if line.continuesWith(".md", e): return true
    var k = e
    while k < line.len and line[k] in {'`', ' '}: inc k
    if line.continuesWith(Section, k): return true

proc privateRef(line: string): string =
  ## Which rule the line breaks, or "".
  if line.repoNameRef: return "repository name"
  if line.milestoneRef: return "milestone plan path"
  if line.specDocRef: return "design document"

proc trackedFiles(): seq[string] =
  ## The files git tracks in this repository, relative to its root. Raises
  ## when git cannot list them.
  let (output, code) = execCmdEx(quoteShellCommand(
    ["git", "-C", RepoRoot, "ls-files", "-z", "--cached"]))
  if code != 0:
    raise newException(OSError, "git ls-files failed (" & $code & "): " & output)
  for path in output.split('\0'):
    if path.len > 0: result.add path

proc madeUpRepo(kind: string): string = "example" & Dash & kind

suite "the detectors catch a planted reference with a made-up name":
  test "project-management and specification repository names":
    for kind in RepoKinds:
      check privateRef("## see `" & madeUpRepo(kind) & "/Some/Doc.md`") ==
        "repository name"
      check privateRef("# github.com/example-org/" & madeUpRepo(kind)) ==
        "repository name"
      check privateRef("  " & madeUpRepo(kind) & ", branch main") ==
        "repository name"
  test "milestone plan paths":
    check privateRef("## `" & MilestoneDir & "/Made-Up.txt`") ==
      "milestone plan path"
    check privateRef("## `Made-Up." & MilestoneDir & ".txt` (M3)") ==
      "milestone plan path"
  test "design documents cited by name":
    check privateRef("## see `Made-Up-Design" & ".md` for the protocol") ==
      "design document"
    check privateRef("## (`Made-Up-Traps` " & Section & "12) applies") ==
      "design document"
    check privateRef("## Made-Up-Design " & Section & "4.2a covers it") ==
      "design document"
  test "near-misses are not flagged":
    check privateRef("## the reactive root that native HMR builds on") == ""
    check privateRef("    nim c -r tests/test_basic.nim") == ""
    check privateRef("isonim-freya and isonim-gpui, see README.md") == ""
    check privateRef("# meet at 3" & Dash & "pm; run npm install") == ""
    check privateRef("# Content-Type: text/plain, Mach-O, X-Api-Key") == ""
    check privateRef("# the Made-Up-Design module, not a document") == ""
    check privateRef("# a single Word.md is not a hyphenated name") == ""

suite "the checkout's tracked files":
  let files = trackedFiles()
  var scanned: seq[string]
  for f in files:
    let path = RepoRoot / f
    if not fileExists(path): continue  # deleted in the worktree, not yet staged
    if '\0' in readFile(path): continue
    scanned.add f
  echo "  scanned ", scanned.len, " of ", files.len, " tracked files"

  test "the gate read the right tree":
    check scanned.len >= 40
    for f in ["repro.nim", "Justfile", ".github/workflows/ci-reprobuild.yml",
              ".pre-commit-config.yaml",
              "src/isonim_freya/reactive_root.nim",
              "tests/test_render_native_freya_reactive.nim",
              "tests/test_freya_reconciler_identity.nim",
              "tools/check_exported_symbols.sh"]:
      checkpoint f
      check f in scanned

  test "no tracked file points at a private document":
    for f in scanned:
      let lines = readFile(RepoRoot / f).splitLines
      for n, line in lines:
        let rule = privateRef(line)
        if rule.len > 0:
          checkpoint f & ":" & $(n + 1) & ": " & rule & ": " & line.strip
          fail()
