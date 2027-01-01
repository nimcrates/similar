## Tests for similar: the Myers diff core, hand-verified op sequences
## (including the task's "aaa" vs "aab"), the crate's deterministic
## op-sequence vectors (its src tests + insta snapshots), plus line diffs.
import std/[syncio, assertions]
import similar

proc sameOps(xs, ys: seq[DiffOp]): bool =
  if len(xs) != len(ys):
    return false
  for i in 0 ..< len(xs):
    if not (xs[i] == ys[i]):
      return false
  result = true

proc sameOpGroups(xs, ys: seq[seq[DiffOp]]): bool =
  if len(xs) != len(ys):
    return false
  for i in 0 ..< len(xs):
    if not sameOps(xs[i], ys[i]):
      return false
  result = true

proc main =
  var empty: seq[int] = newSeq[int]()

  # -- identical / empty inputs --------------------------------------------
  assert sameOps(diffOps(@[1, 2, 3], @[1, 2, 3]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 3, newStart: 0, newLen: 3)])
  assert sameOps(diffOps(empty, empty), newSeq[DiffOp]())
  assert sameOps(groupedOps(empty, empty), newSeq[DiffOp]())

  # -- pure insert / pure delete -------------------------------------------
  assert sameOps(diffOps(@[1], empty),
      @[DiffOp(tag: ctDelete, oldStart: 0, oldLen: 1, newStart: 0, newLen: 0)])
  assert sameOps(diffOps(empty, @[1]),
      @[DiffOp(tag: ctInsert, oldStart: 0, oldLen: 0, newStart: 0, newLen: 1)])
  assert sameOps(diffOps(empty, @[1, 2, 3]),
      @[DiffOp(tag: ctInsert, oldStart: 0, oldLen: 0, newStart: 0, newLen: 3)])

  # -- one substitution ("a" vs "b") ---------------------------------------
  assert sameOps(diffOps(@[1], @[2]),
      @[DiffOp(tag: ctDelete, oldStart: 0, oldLen: 1, newStart: 0, newLen: 0),
        DiffOp(tag: ctInsert, oldStart: 1, oldLen: 0, newStart: 0, newLen: 1)])
  assert sameOps(groupedOps(@[1], @[2]),
      @[DiffOp(tag: ctReplace, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1)])

  # -- "aaa" vs "aab" (the task's hand-verified pair) ----------------------
  assert sameOps(diffOps(@[1, 1, 1], @[1, 1, 2]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2),
        DiffOp(tag: ctDelete, oldStart: 2, oldLen: 1, newStart: 2, newLen: 0),
        DiffOp(tag: ctInsert, oldStart: 3, oldLen: 0, newStart: 2, newLen: 1)])
  assert sameOps(groupedOps(@[1, 1, 1], @[1, 1, 2]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2),
        DiffOp(tag: ctReplace, oldStart: 2, oldLen: 1, newStart: 2, newLen: 1)])

  # -- delete + insert in the middle ---------------------------------------
  assert sameOps(diffOps(@[1, 2], @[2]),
      @[DiffOp(tag: ctDelete, oldStart: 0, oldLen: 1, newStart: 0, newLen: 0),
        DiffOp(tag: ctEqual, oldStart: 1, oldLen: 1, newStart: 0, newLen: 1)])
  assert sameOps(diffOps(@[2], @[1, 2]),
      @[DiffOp(tag: ctInsert, oldStart: 0, oldLen: 0, newStart: 0, newLen: 1),
        DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 1, newLen: 1)])
  assert sameOps(diffOps(@[1, 2, 3, 4, 5, 6], @[1, 2, 5, 6]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2),
        DiffOp(tag: ctDelete, oldStart: 2, oldLen: 2, newStart: 2, newLen: 0),
        DiffOp(tag: ctEqual, oldStart: 4, oldLen: 2, newStart: 2, newLen: 2)])
  assert sameOps(groupedOps(@[1, 2, 3, 4, 5, 6], @[1, 2, 5, 6]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2),
        DiffOp(tag: ctDelete, oldStart: 2, oldLen: 2, newStart: 2, newLen: 0),
        DiffOp(tag: ctEqual, oldStart: 4, oldLen: 2, newStart: 2, newLen: 2)])

  # -- a delete-only change stays a Delete in groupedOps --------------------
  assert sameOps(groupedOps(@[1, 2, 3], @[1, 3]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
        DiffOp(tag: ctDelete, oldStart: 1, oldLen: 1, newStart: 1, newLen: 0),
        DiffOp(tag: ctEqual, oldStart: 2, oldLen: 1, newStart: 1, newLen: 1)])

  # -- the op ranges really index the sequences -----------------------------
  block:
    let a = @["x", "y", "z"]
    let b = @["x", "w", "z"]
    let ops = groupedOps(a, b)
    assert len(ops) == 3
    assert ops[0].tag == ctEqual and a[ops[0].oldStart] == "x"
    assert ops[1].tag == ctReplace and a[ops[1].oldStart] == "y" and
        b[ops[1].newStart] == "w"
    assert ops[2].tag == ctEqual and a[ops[2].oldStart] == "z"

  # -- line diffs ------------------------------------------------------------
  assert sameOps(diffLines("a\nb\nc\n", "a\nc\nd\n"),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
        DiffOp(tag: ctDelete, oldStart: 1, oldLen: 1, newStart: 1, newLen: 0),
        DiffOp(tag: ctEqual, oldStart: 2, oldLen: 1, newStart: 1, newLen: 1),
        DiffOp(tag: ctInsert, oldStart: 3, oldLen: 0, newStart: 2, newLen: 1)])
  assert sameOps(diffLines("a\nb", "a\nc"),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
        DiffOp(tag: ctReplace, oldStart: 1, oldLen: 1, newStart: 1, newLen: 1)])
  assert sameOps(diffLines("same\nlines", "same\nlines"),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2)])
  assert len(splitLines("a\nb\n")) == 2
  assert len(splitLines("a\nb")) == 2

  # -- diffLines ranges index the split lines --------------------------------
  block:
    let a = "The quick brown fox\njumps over\nthe lazy dog"
    let b = "The quick brown fox\nleaps over\nthe lazy dog"
    let ops = diffLines(a, b)
    assert len(ops) == 3
    assert ops[1].tag == ctReplace and ops[1].oldLen == 1 and
        ops[1].newLen == 1

  # -- the crate's deterministic op-sequence vectors -------------------------
  # algorithms/myers.rs test_diff (+ its snapshot): a=[0..4], b=[0,1,2,9,4]
  assert sameOps(groupedOps(@[0, 1, 2, 3, 4], @[0, 1, 2, 9, 4]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 3, newStart: 0, newLen: 3),
        DiffOp(tag: ctReplace, oldStart: 3, oldLen: 1, newStart: 3, newLen: 1),
        DiffOp(tag: ctEqual, oldStart: 4, oldLen: 1, newStart: 4, newLen: 1)])
  # algorithms/myers.rs test_contiguous (+ its snapshot)
  assert sameOps(groupedOps(@[0, 1, 2, 3, 4, 4, 4, 5], @[0, 1, 2, 8, 9, 4, 4, 7]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 3, newStart: 0, newLen: 3),
        DiffOp(tag: ctReplace, oldStart: 3, oldLen: 1, newStart: 3, newLen: 2),
        DiffOp(tag: ctEqual, oldStart: 4, oldLen: 2, newStart: 5, newLen: 2),
        DiffOp(tag: ctReplace, oldStart: 6, oldLen: 2, newStart: 7, newLen: 1)])
  # algorithms/replace.rs test_replace
  assert sameOps(groupedOps(@[0, 1, 2, 3, 4], @[0, 1, 2, 7, 8, 9]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 3, newStart: 0, newLen: 3),
        DiffOp(tag: ctReplace, oldStart: 3, oldLen: 2, newStart: 3, newLen: 3)])
  # algorithms/replace.rs test_mayers_replace: the crate's 9-line example
  block:
    let a = @[">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>\n", "a\n", "b\n", "c\n",
        "================================\n", "d\n", "e\n", "f\n",
        "<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<\n"]
    let b = @[">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>\n", "x\n", "b\n", "c\n",
        "================================\n", "y\n", "e\n", "f\n",
        "<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<\n"]
    assert sameOps(groupedOps(a, b),
        @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
          DiffOp(tag: ctReplace, oldStart: 1, oldLen: 1, newStart: 1, newLen: 1),
          DiffOp(tag: ctEqual, oldStart: 2, oldLen: 3, newStart: 2, newLen: 3),
          DiffOp(tag: ctReplace, oldStart: 5, oldLen: 1, newStart: 5, newLen: 1),
          DiffOp(tag: ctEqual, oldStart: 6, oldLen: 3, newStart: 6, newLen: 3)])
  # common.rs test_non_string_iter_change: [1,2,3] vs [1,2,4] groups into
  # an Equal run + one Replace (the crate iterates its Delete/Insert items)
  assert sameOps(groupedOps(@[1, 2, 3], @[1, 2, 4]),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 2, newStart: 0, newLen: 2),
        DiffOp(tag: ctReplace, oldStart: 2, oldLen: 1, newStart: 2, newLen: 1)])
  # algorithms/myers.rs test_small_side_exact (first variant): tiny old
  # fully disjoint from a large new = one Delete + one Insert
  block:
    var big = newSeq[int]()
    for x in 10 .. 1009:
      big.add x
    assert sameOps(diffOps(@[1], big),
        @[DiffOp(tag: ctDelete, oldStart: 0, oldLen: 1, newStart: 0, newLen: 0),
          DiffOp(tag: ctInsert, oldStart: 1, oldLen: 0, newStart: 0, newLen: 1000)])

  # -- the crate's TextDiff line-diff vectors (text/mod.rs) -------------------
  # test_captured_ops / test_line_ops: "stuff" -> "amazing stuff"
  assert sameOps(diffLines(
      "Hello World\nsome stuff here\nsome more stuff here\n",
      "Hello World\nsome amazing stuff here\nsome more stuff here\n"),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
        DiffOp(tag: ctReplace, oldStart: 1, oldLen: 1, newStart: 1, newLen: 1),
        DiffOp(tag: ctEqual, oldStart: 2, oldLen: 1, newStart: 2, newLen: 1)])
  # test_owned_inputs: "a\nb\n" vs "a\nc\n"
  assert sameOps(diffLines("a\nb\n", "a\nc\n"),
      @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 1, newStart: 0, newLen: 1),
        DiffOp(tag: ctReplace, oldStart: 1, oldLen: 1, newStart: 1, newLen: 1)])

  # -- the crate's cost-regression vectors (algorithms/myers.rs) -------------
  # test_front_anchor_regressions_stay_exact: equal_len 97, edit cost 100
  block:
    var oldSeq = newSeq[int]()
    oldSeq.add 0
    oldSeq.add 1
    for x in 10 .. 105:
      oldSeq.add x
    var newSeq = newSeq[int]()
    newSeq.add 1
    newSeq.add 2
    for x in 10 .. 105:
      newSeq.add x
    for x in 1000 .. 1097:
      newSeq.add x
    let ops = groupedOps(oldSeq, newSeq)
    var equalLen = 0
    var cost = 0
    for op in ops:
      if op.tag == ctEqual:
        equalLen += op.oldLen
      elif op.tag == ctDelete:
        cost += op.oldLen
      elif op.tag == ctInsert:
        cost += op.newLen
      else:
        cost += op.oldLen + op.newLen
    assert equalLen == 97
    assert cost == 100
  # the alternating case: myers cost must stay 99 (n+m-2*LCS)
  block:
    var oldSeq = newSeq[int]()
    for i in 0 .. 98:
      oldSeq.add i mod 2
    var newSeq = newSeq[int]()
    for i in 1 .. 98:
      newSeq.add oldSeq[i]
    for i in 0 .. 98:
      newSeq.add oldSeq[i]
    newSeq.add 0
    var cost = 0
    for op in groupedOps(oldSeq, newSeq):
      if op.tag == ctEqual:
        discard
      elif op.tag == ctDelete:
        cost += op.oldLen
      elif op.tag == ctInsert:
        cost += op.newLen
      else:
        cost += op.oldLen + op.newLen
    assert cost == 99
  # test_myers_reduction_and_raw_myers_preserve_sparse_match: one sparse
  # match between two disjoint ranges survives (sum of equal lens == 1)
  block:
    var oldSeq = newSeq[int]()
    for x in 0 .. 1023:
      oldSeq.add x
    var newSeq = newSeq[int]()
    for x in 10000 .. 11023:
      newSeq.add x
    newSeq[512] = oldSeq[256]
    var equalLen = 0
    for op in diffOps(oldSeq, newSeq):
      if op.tag == ctEqual:
        equalLen += op.oldLen
    assert equalLen == 1

  # -- the crate's op grouping vectors (capture.rs / common.rs) ---------------
  # test_capture_hook_grouping: 1..99 with positions 10/13/16/34 changed to
  # 1000 groups into exactly the crate's two snapshot clusters (n = 3)
  block:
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
    assert sameOpGroups(groups,
        @[@[DiffOp(tag: ctEqual, oldStart: 7, oldLen: 3, newStart: 7, newLen: 3),
            DiffOp(tag: ctReplace, oldStart: 10, oldLen: 1, newStart: 10, newLen: 1),
            DiffOp(tag: ctEqual, oldStart: 11, oldLen: 2, newStart: 11, newLen: 2),
            DiffOp(tag: ctReplace, oldStart: 13, oldLen: 1, newStart: 13, newLen: 1),
            DiffOp(tag: ctEqual, oldStart: 14, oldLen: 2, newStart: 14, newLen: 2),
            DiffOp(tag: ctReplace, oldStart: 16, oldLen: 1, newStart: 16, newLen: 1),
            DiffOp(tag: ctEqual, oldStart: 17, oldLen: 3, newStart: 17, newLen: 3)],
          @[DiffOp(tag: ctEqual, oldStart: 31, oldLen: 3, newStart: 31, newLen: 3),
            DiffOp(tag: ctReplace, oldStart: 34, oldLen: 1, newStart: 34, newLen: 1),
            DiffOp(tag: ctEqual, oldStart: 35, oldLen: 3, newStart: 35, newLen: 3)]])
  # long leading/trailing equal runs are trimmed to `n` of context
  block:
    let ops = @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 100, newStart: 0, newLen: 100),
      DiffOp(tag: ctDelete, oldStart: 100, oldLen: 1, newStart: 100, newLen: 0),
      DiffOp(tag: ctInsert, oldStart: 101, oldLen: 0, newStart: 100, newLen: 1),
      DiffOp(tag: ctEqual, oldStart: 101, oldLen: 50, newStart: 101, newLen: 50)]
    let groups = groupDiffOps(ops, 3)
    assert sameOpGroups(groups,
        @[@[DiffOp(tag: ctEqual, oldStart: 97, oldLen: 3, newStart: 97, newLen: 3),
            DiffOp(tag: ctDelete, oldStart: 100, oldLen: 1, newStart: 100, newLen: 0),
            DiffOp(tag: ctInsert, oldStart: 101, oldLen: 0, newStart: 100, newLen: 1),
            DiffOp(tag: ctEqual, oldStart: 101, oldLen: 3, newStart: 101, newLen: 3)]])
  # a mid equal run longer than 2*n splits the groups apart
  block:
    let ops = @[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 5, newStart: 0, newLen: 5),
      DiffOp(tag: ctDelete, oldStart: 5, oldLen: 2, newStart: 5, newLen: 0),
      DiffOp(tag: ctEqual, oldStart: 7, oldLen: 10, newStart: 5, newLen: 10),
      DiffOp(tag: ctInsert, oldStart: 17, oldLen: 0, newStart: 15, newLen: 2),
      DiffOp(tag: ctEqual, oldStart: 17, oldLen: 4, newStart: 17, newLen: 4)]
    let groups = groupDiffOps(ops, 3)
    assert sameOpGroups(groups,
        @[@[DiffOp(tag: ctEqual, oldStart: 2, oldLen: 3, newStart: 2, newLen: 3),
            DiffOp(tag: ctDelete, oldStart: 5, oldLen: 2, newStart: 5, newLen: 0),
            DiffOp(tag: ctEqual, oldStart: 7, oldLen: 3, newStart: 5, newLen: 3)],
          @[DiffOp(tag: ctEqual, oldStart: 14, oldLen: 3, newStart: 12, newLen: 3),
            DiffOp(tag: ctInsert, oldStart: 17, oldLen: 0, newStart: 15, newLen: 2),
            DiffOp(tag: ctEqual, oldStart: 17, oldLen: 3, newStart: 17, newLen: 3)]])
  # an all-equal op list groups to nothing
  assert len(groupDiffOps(@[DiffOp(tag: ctEqual, oldStart: 0, oldLen: 10,
      newStart: 0, newLen: 10)], 3)) == 0
  assert len(groupDiffOps(newSeq[DiffOp](), 3)) == 0

  echo "similar: all tests passed"

main()
