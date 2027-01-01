# similar — Myers diff for Nimony

![CI](https://github.com/NimCrates/similar/actions/workflows/ci.yml/badge.svg)

A **Nimony** port of the Rust [`similar`](https://crates.io/crates/similar) crate. Built for **Nimony 6.0.0**
(commit `a02d1c5c4`, 2026-12-29). See [status.md](status.md) for what is ported and how it differs.

## Installation

```sh
nimble install https://github.com/NimCrates/similar
# or, inside an Atlas workspace
atlas use https://github.com/NimCrates/similar
```

Then add the package to Nimony's search path: `nimony c -p:"$(nimble path similar)" app.nim`
(repeat `-p:` for each dependency).

## Dependencies

None.

## Development

```sh
nimble typecheck   # nimony check
nimble test        # test suite
nimble doctest     # run the examples below
nimble docs        # HTML docs in docs/
```

A port of the Rust `similar` crate's core: the classical Myers O(ND)
shortest-edit-script diff over arbitrary sequences, exposed as lists of
`DiffOp`s (the crate's `ChangeTag`/`DiffOp`), the crate's Replace
grouping and hunk clustering, plus a line-diff convenience over strings.

## Import

Each example imports what it needs — typically `import std/[syncio, assertions]`
plus `import similar`. Every ```nim block in this file is a complete,
runnable program; `nimble doctest` compiles and runs them all.

## API

| Symbol | Kind | Description |
|---|---|---|
| `ChangeTag` | enum | Equal / Delete / Insert / Replace (the crate's tag) |
| `DiffOp` | object | `tag`, `oldStart`, `oldLen`, `newStart`, `newLen` |
| `diffOps[T: Equatable](a, b: openArray[T]): seq[DiffOp]` | proc | Myers diff: maximal runs of Equal/Delete/Insert, forward order |
| `groupedOps[T](a, b): seq[DiffOp]` | proc | the crate's Replace grouping: Delete+Insert runs between equals merge into one Replace |
| `groupDiffOps(ops: seq[DiffOp]; n: int): seq[seq[DiffOp]]` | proc | the crate's `group_diff_ops`: hunk-style clusters, `n` lines of context |
| `diffLines(a, b: string): seq[DiffOp]` | proc | grouped line diff (split on '\n') |
| `splitLines(s: string): seq[string]` | proc | the line splitter (trailing newline adds no empty line) |

## Example 1 — a diff with a replacement

```nim
import std/[syncio, assertions]
import similar

# "aaa" vs "aab": equal prefix, then one substituted element:
let ops = groupedOps(@[1, 1, 1], @[1, 1, 2])
assert len(ops) == 2
assert ops[0].tag == ctEqual and ops[0].oldLen == 2
assert ops[1].tag == ctReplace and ops[1].oldStart == 2 and
    ops[1].newLen == 1

# the raw ops keep the Delete and Insert runs separate:
let raw = diffOps(@[1, 1, 1], @[1, 1, 2])
assert len(raw) == 3
assert raw[1].tag == ctDelete and raw[2].tag == ctInsert

# the crate's own test_diff vector (algorithms/myers.rs):
assert len(groupedOps(@[0, 1, 2, 3, 4], @[0, 1, 2, 9, 4])) == 3
echo "basic diff OK"
```

## Example 2 — a line diff

```nim
import std/[syncio, assertions]
import similar

let a = "The quick brown fox\njumps over\nthe lazy dog"
let b = "The quick brown fox\nleaps over\nthe lazy dog"
let ops = diffLines(a, b)
assert len(ops) == 3
assert ops[1].tag == ctReplace

# op ranges index the split lines:
let olds = splitLines(a)
let news = splitLines(b)
echo "changed line: " & olds[ops[1].oldStart] & " -> " &
    news[ops[1].newStart]
assert olds[ops[1].oldStart] == "jumps over"
assert news[ops[1].newStart] == "leaps over"
echo "line diff OK"
```

## Example 3 — grouping ops into hunks

```nim
import std/[syncio, assertions]
import similar

# the crate's test_capture_hook_grouping vector (algorithms/capture.rs):
# 1..99 with positions 10/13/16/34 changed to 1000 clusters into two
# change groups when the context radius is 3:
var rng = newSeq[int]()
for x in 1 .. 99:
  rng.add x
var rngNew = newSeq[int]()
for x in 1 .. 99:
  if x == 11 or x == 14 or x == 17 or x == 35:
    rngNew.add 1000
  else:
    rngNew.add x

let groups = groupDiffOps(groupedOps(rng, rngNew), 3)
assert len(groups) == 2
# the groups index real positions: the first change is at line 10
assert groups[0][1].tag == ctReplace and groups[0][1].oldStart == 10 and
    rng[groups[0][1].oldStart] == 11 and
    rngNew[groups[0][1].newStart] == 1000
# the second cluster starts after the long equal run was cut to 3
assert groups[1][0].tag == ctEqual and groups[1][0].oldStart == 31
echo "grouping OK"
```

## Notes

- Only the plain Myers algorithm is ported (the crate's `algorithms::myers`
  core): patience mode, unicode hints, deadlines and the crate's
  iterator/`Change` item API are not ported — walk the returned ops.
- A change block is emitted as its Delete run followed by its Insert run;
  `groupedOps` merges those runs into a single Replace (the crate's
  `Replace` hook semantics, which its Capture pipeline and `iter.rs`
  change iterators are built on).
- `groupDiffOps` is the crate's `group_diff_ops` (common.rs) — the
  clustering used to build unified-diff-style hunks.
- See [status.md](status.md) for the full deviation list.

## Credits and license

Ported from [`similar`](https://crates.io/crates/similar); credit for the design belongs to its authors. The Nim port is by Ghazali.
License: `Apache-2.0`. See [LICENSE](LICENSE).
