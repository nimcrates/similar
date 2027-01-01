# similar — port of Rust's `similar` crate (Myers diff core)

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

The classical Myers O(ND) shortest-edit-script diff, exposed as `DiffOp`
lists like the crate's `Capture` pipeline, with the crate's `Replace`
grouping (Delete + Insert runs between equal runs collapse into one
Replace op), the crate's `group_diff_ops` hunk clustering, and a
line-diff convenience.

## What is ported
- `diffOps[T: Equatable](a, b)`: the crate's myers core (forward path
  with the V-diagonal trace, then backtracking through the trace to
  recover the edit script; the backtrack's tie-breaks match the crate's
  `if k == -d or (k != d and v[k-1] < v[k+1])` rule). Emits maximal runs
  of Equal / Delete / Insert in forward order.
- `groupedOps[T](a, b)`: the crate's `Replace` hook (replace.rs) as a
  one-shot pass — the Delete and Insert runs between two equal runs
  collapse into a single Replace op (a lone run stays Delete / Insert,
  however many Delete/Insert runs make up the block, exactly like the
  hook's pending-run accumulator).
- `groupDiffOps(ops, n)`: the crate's `group_diff_ops` (common.rs, the
  machinery behind hunk building): trims the leading/trailing equal runs
  down to `n` lines of context and splits groups at equal runs longer
  than `2*n`.
- `diffLines(a, b: string)`: grouped diff of two strings split on '\n'.
- `splitLines`: the line splitter used by `diffLines`.

## Deviations from the Rust crate
- Only the plain Myers algorithm is ported; the crate's patience mode,
  its unicode/serde/inline features, deadlines, `TextDiff` builders,
  iterators and `Change` item API are not ported (walk the op lists).
- No lifetimes/generic iterators: sequences are `openArray[T]` with
  `T: Equatable`.
- The crate's `Compact` hook (semantic cleanup that shifts hunks to
  connect them) is not ported; the ported vectors do not depend on it.

## Tests
`tests/test_similar.nim` covers hand-verified op sequences (identical /
empty inputs, pure inserts and deletes, single substitution "a" vs "b",
the "aaa" vs "aab" case, multi-element deletions, grouped Replace
merging, op ranges indexing the source sequences, line diffs) plus the
crate's own deterministic op-sequence vectors: `test_diff`,
`test_contiguous`, `test_replace`, `test_mayers_replace` (replace.rs),
`test_non_string_iter_change` (common.rs), `test_captured_ops`,
`test_owned_inputs` (text/mod.rs), `test_small_side_exact` and the two
`test_front_anchor_regressions_stay_exact` cost checks, the sparse-match
preservation check (myers.rs), and `test_capture_hook_grouping`
(capture.rs, through `groupDiffOps`) — each matching the crate's
snapshot op sequences exactly.
Run with `nimble test`.
