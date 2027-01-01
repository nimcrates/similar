## similar — a port of the Rust `similar` crate's core diff algorithms to
## Nimony: Myers diff over arbitrary sequences, exposed as op lists.
##
## Public API:
## - `ChangeTag` — the crate's `ChangeTag` (Equal/Delete/Insert/Replace).
## - `DiffOp` — the crate's `DiffOp`: tag + oldStart/oldLen/newStart/newLen.
## - `diffOps[T: Equatable](a, b)` — the classical Myers O(ND) algorithm
##   (the crate's `algorithms::myers` core): maximal runs of Equal /
##   Delete / Insert, in forward order.
## - `groupedOps[T](a, b)` — the crate's `Replace` hook (replace.rs): the
##   Delete and Insert runs between two equal runs collapse into a single
##   Replace op (the op stream the crate's Capture/Replace pipeline and
##   `iter.rs`'s change iterators are built on).
## - `groupDiffOps(ops, n)` — the crate's `group_diff_ops` (common.rs):
##   cluster the ops into hunk-style groups separated by long equal runs.
## - `diffLines(a, b: string): seq[DiffOp]` — grouped diff of two strings
##   split on '\n' (a line diff).
## - `splitLines(s)` — the line splitter used by `diffLines` (a trailing
##   newline adds no extra empty line).
##
## Deviations from the crate (see status.md):
## - Only the plain Myers algorithm is ported; the crate's patience mode,
##   its unicode/serde/inline features and deadlines are not.
## - Ops are plain values; the crate's iterator/Change-item API is not
##   ported (walk the returned ops instead).
## - No exceptions: all procedures return values.

import std/assertions

type
  ChangeTag* {.pure.} = enum
    ctEqual, ctDelete, ctInsert, ctReplace
      ## The crate's `ChangeTag`: Equal / Delete / Insert / Replace.

  DiffOp* = object
    ## The crate's `DiffOp`: one run of changes plus its ranges into the
    ## old (`a`) and new (`b`) sequences.
    tag*: ChangeTag
    oldStart*: int
    oldLen*: int
    newStart*: int
    newLen*: int

func `==`*(x, y: DiffOp): bool =
  x.tag == y.tag and x.oldStart == y.oldStart and x.oldLen == y.oldLen and
      x.newStart == y.newStart and x.newLen == y.newLen

type
  Edit = object
    kind: int  # 0 = equal step, 1 = delete, 2 = insert
    o: int     # old position (index into a)
    nw: int    # new position (index into b)

proc diffOps*[T: Equatable](a, b: openArray[T]): seq[DiffOp] =
  ## Classical Myers O(ND) shortest-edit-script algorithm over `a` and `b`
  ## (the crate's myers core). Returns maximal runs of Equal / Delete /
  ## Insert in forward order; a change block is emitted as its Delete run
  ## followed by its Insert run.
  result = newSeq[DiffOp]()
  let n = len(a)
  let m = len(b)
  let maxD = n + m
  let off = maxD
  # v[k + off] = furthest x reached on diagonal k
  var v = newSeq[int](2 * maxD + 2)
  var trace = newSeq[seq[int]]()
  var dFinal = -1
  block search:
    for d in 0 .. maxD:
      var vc = newSeq[int](len(v))
      var t = 0
      while t < len(v):
        vc[t] = v[t]
        inc t
      trace.add vc
      var k = -d
      while k <= d:
        var x = 0
        if k == -d or (k != d and v[k - 1 + off] < v[k + 1 + off]):
          x = v[k + 1 + off]          # move down: insert from b
        else:
          x = v[k - 1 + off] + 1      # move right: delete from a
        var y = x - k
        while x < n and y < m and a[x] == b[y]:
          inc x
          inc y
        v[k + off] = x
        if x >= n and y >= m:
          dFinal = d
          break search
        inc k, 2
  assert dFinal >= 0
  # backtrack through the trace, collecting steps in reverse order
  var edits = newSeq[Edit]()
  var x = n
  var y = m
  var d = dFinal
  while d >= 0:
    let v = trace[d]
    let k = x - y
    var prevK = 0
    if k == -d or (k != d and v[k - 1 + off] < v[k + 1 + off]):
      prevK = k + 1
    else:
      prevK = k - 1
    let prevX = v[prevK + off]
    let prevY = prevX - prevK
    while x > prevX and y > prevY:
      edits.add Edit(kind: 0, o: x - 1, nw: y - 1)
      dec x
      dec y
    if d > 0:
      if x == prevX:
        edits.add Edit(kind: 2, o: prevX, nw: prevY)  # insert b[prevY]
      else:
        edits.add Edit(kind: 1, o: prevX, nw: prevY)  # delete a[prevX]
    x = prevX
    y = prevY
    dec d
  # forward pass: coalesce consecutive steps into maximal ops
  var i = len(edits) - 1
  while i >= 0:
    let e = edits[i]
    var j = i
    var cnt = 0
    while j >= 0 and edits[j].kind == e.kind:
      inc cnt
      dec j
    # `e` is the run's first element in forward order (the edits list is
    # in reverse), so its positions are the run's start positions.
    if e.kind == 0:
      result.add DiffOp(tag: ctEqual, oldStart: e.o, oldLen: cnt,
          newStart: e.nw, newLen: cnt)
    elif e.kind == 1:
      result.add DiffOp(tag: ctDelete, oldStart: e.o, oldLen: cnt,
          newStart: e.nw, newLen: 0)
    else:
      result.add DiffOp(tag: ctInsert, oldStart: e.o, oldLen: 0,
          newStart: e.nw, newLen: cnt)
    i = j

type
  PendingGroup = object
    ## The `Replace` hook's pending state (replace.rs): one accumulated
    ## delete run and one accumulated insert run, flushed when the next
    ## equal run arrives (or at the end).
    delStart: int  # -1 while no delete run is pending
    delLen: int
    delNew: int     # new index recorded with the delete run
    insNew: int     # -1 while no insert run is pending
    insLen: int
    insOld: int     # old index recorded with the insert run

proc flushPendingGroup(p: var PendingGroup; res: var seq[DiffOp]) =
  ## `Replace::flush_del_ins`: emit the pending runs as one Replace (or a
  ## lone Delete / lone Insert), then clear the state.
  if p.delStart >= 0:
    if p.insNew >= 0:
      res.add DiffOp(tag: ctReplace, oldStart: p.delStart, oldLen: p.delLen,
          newStart: p.insNew, newLen: p.insLen)
    else:
      res.add DiffOp(tag: ctDelete, oldStart: p.delStart, oldLen: p.delLen,
          newStart: p.delNew, newLen: 0)
    p.delStart = -1
  elif p.insNew >= 0:
    res.add DiffOp(tag: ctInsert, oldStart: p.insOld, oldLen: 0,
        newStart: p.insNew, newLen: p.insLen)
  p.insNew = -1

proc groupedOps*[T: Equatable](a, b: openArray[T]): seq[DiffOp] =
  ## `diffOps` plus the crate's `Replace` hook (replace.rs): the Delete and
  ## Insert runs between two equal runs collapse into a single Replace op
  ## covering both ranges; a lone run stays a Delete / Insert. This is the
  ## op stream the crate's `Capture`+`Replace` pipeline (and through it
  ## `iter.rs`'s change iterators) is built on.
  let raw = diffOps(a, b)
  result = newSeq[DiffOp]()
  var p = PendingGroup(delStart: -1, insNew: -1, delLen: 0, delNew: 0,
      insLen: 0, insOld: 0)
  var i = 0
  while i < len(raw):
    let op = raw[i]
    if op.tag == ctEqual:
      flushPendingGroup(p, result)
      result.add op
    elif op.tag == ctDelete:
      # merge into the pending delete run (contiguous in the old sequence)
      if p.delStart >= 0:
        p.delLen += op.oldLen
      else:
        p.delStart = op.oldStart
        p.delLen = op.oldLen
        p.delNew = op.newStart
    else:  # ctInsert
      # merge into the pending insert run (contiguous in the new sequence)
      if p.insNew >= 0:
        p.insLen += op.newLen
      else:
        p.insNew = op.newStart
        p.insLen = op.newLen
        p.insOld = op.oldStart
    inc i
  flushPendingGroup(p, result)

proc groupDiffOps*(ops: seq[DiffOp]; n: int): seq[seq[DiffOp]] =
  ## The crate's `group_diff_ops` (common.rs, used for hunk building):
  ## isolate change clusters by trimming long equal runs down to `n` lines
  ## of context at the start and end of the op list, and splitting a group
  ## at any equal run longer than `2*n`. Returns one op group per cluster.
  result = newSeq[seq[DiffOp]]()
  if len(ops) == 0:
    return
  var pending = newSeq[DiffOp]()
  var i = 0
  while i < len(ops):
    var op = ops[i]
    if op.tag == ctEqual:
      # trim the first (resp. last) equal run down to `n` of context
      if i == 0:
        let offset = if op.oldLen > n: op.oldLen - n else: 0
        op.oldStart += offset
        op.newStart += offset
        op.oldLen -= offset
        op.newLen -= offset
      if i == len(ops) - 1:
        let excess = if op.oldLen > n: op.oldLen - n else: 0
        op.oldLen -= excess
        op.newLen -= excess
      if op.oldLen > n * 2:
        # large unchanged run: close the group after `n` of context and
        # start the next one with the trailing `n`
        var head = op
        head.oldLen = n
        head.newLen = n
        pending.add head
        result.add pending
        pending = newSeq[DiffOp]()
        let offset = op.oldLen - n
        var tail = op
        tail.oldStart += offset
        tail.newStart += offset
        tail.oldLen = op.oldLen - offset
        tail.newLen = op.newLen - offset
        pending.add tail
      else:
        pending.add op
    else:
      pending.add op
    inc i
  if len(pending) > 0 and
      not (len(pending) == 1 and pending[0].tag == ctEqual):
    result.add pending

proc splitLines*(s: string): seq[string] =
  ## Split `s` into lines on '\n' (a trailing newline adds no extra empty
  ## line; the empty string is a single empty line).
  result = newSeq[string]()
  var cur = ""
  var i = 0
  while i < s.len:
    if s[i] == '\n':
      result.add cur
      cur = ""
    else:
      cur.add s[i]
    inc i
  if cur.len > 0:
    result.add cur
  elif len(result) == 0:
    result.add ""

proc diffLines*(a, b: string): seq[DiffOp] =
  ## A line diff: `groupedOps` over `a` and `b` split on '\n'.
  result = groupedOps(splitLines(a), splitLines(b))
