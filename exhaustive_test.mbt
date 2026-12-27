///|
/// Independent oracle. Enumerate all subsets of K_(l,r) exactly once per
/// shape and keep only subsets whose edges share neither rows nor columns.
/// Uses no augmenting paths, residual graph, or production helpers.
fn complete_matchings(l : Int32, r : Int32) -> Array[Int32] {
  let result = []
  for mask in 0..<(1 << (l * r)) {
    let mut rows = 0
    let mut columns = 0
    let mut valid = true
    for index in 0..<(l * r) {
      if (mask & (1 << index)) == 0 {
        continue
      }
      let row = 1 << (index / r)
      let column = 1 << (index % r)
      if (rows & row) != 0 || (columns & column) != 0 {
        valid = false
        break
      }
      rows = rows | row
      columns = columns | column
    }
    if valid {
      result.push(mask)
    }
  }
  result
}

///|
fn optimum_matchings(all : Array[Int32], candidates : Int32) -> Array[Int32] {
  let result = []
  let mut size = 0
  for choice in all {
    if (candidates & choice) != choice {
      continue
    }
    let n = choice.popcnt()
    if n > size {
      size = n
      result.clear()
    }
    if n == size {
      result.push(choice)
    }
  }
  result
}

///|
fn matching_mask(
  pairs : Array[(Int32, Int32)],
  l : Int32,
  r : Int32,
) -> Int32 raise {
  let mut used = 0
  let mut last = -1
  for pair in pairs {
    let (u, v) = pair
    assert_true(u > last && u < l && v >= 0 && v < r)
    last = u
    used = used | (1 << (u * r + v))
  }
  assert_eq(used.popcnt(), pairs.length())
  used
}

///|
fn check_ids(ids : Array[Int32], bound : Int32) -> Unit raise {
  let mut last = -1
  for id in ids {
    assert_true(id > last && id < bound)
    last = id
  }
}

///|
fn check_shortage(
  witness : @matchscope.Shortage?,
  demand : Int32,
  supply : Int32,
  size : Int32,
  edges : Array[(Int32, Int32)],
  flip~ : Bool,
) -> Unit raise {
  if demand == size {
    assert_true(witness is None)
    return
  }
  guard witness is Some(w) else { fail("missing Hall witness") }
  check_ids(w.demand, demand)
  check_ids(w.neighbors, supply)
  assert_eq(w.deficit, demand - size)
  assert_eq(w.demand.length() - w.neighbors.length(), w.deficit)
  for id in 0..<supply {
    let mut touches = false
    for pair in edges {
      let (u, v) = pair
      if (if flip {
          u == id && w.demand.contains(v)
        } else {
          v == id && w.demand.contains(u)
        }) {
        touches = true
        break
      }
    }
    assert_eq(w.neighbors.contains(id), touches)
  }
}

///|
fn check_graph(
  l : Int32,
  r : Int32,
  mask : Int32,
  all : Array[Int32],
) -> Unit raise {
  let input = []
  for i in 0..<(l * r) {
    if (mask & (1 << i)) != 0 {
      input.push((i / r, i % r))
    }
  }
  let best = optimum_matchings(all, mask)
  let mut union = 0
  let mut intersection = mask
  for matching in best {
    union = union | matching
    intersection = intersection & matching
  }
  let g = @matchscope.graph(l, r, input).unwrap()
  let a = g.analyze()
  assert_true(g.verify(a.proof()))
  let reference = matching_mask(a.matching(), l, r)
  assert_true(best.contains(reference))
  assert_eq(a.size, best[0].popcnt())
  assert_eq(a.matching(), g.maximum())
  check_repairs(g, a, mask, all)
  for u in 0..<l {
    check_participation(g, a, Left(u), best, reference)
  }
  for v in 0..<r {
    check_participation(g, a, Right(v), best, reference)
  }
  let listed = a.edges()
  assert_eq(listed.length(), input.length())
  let cover = a.minimum_cover()
  check_ids(cover.left, l)
  check_ids(cover.right, r)
  assert_eq(cover.left.length() + cover.right.length(), a.size)
  for i, triple in listed {
    let (u, v, status) = triple
    let bit = 1 << (u * r + v)
    assert_eq((u, v), input[i])
    assert_true(cover.left.contains(u) || cover.right.contains(v))
    let expected : @matchscope.Status = if (intersection & bit) != 0 {
      Forced
    } else if (union & bit) == 0 {
      Forbidden
    } else {
      Flexible
    }
    assert_eq(status, expected)
    assert_eq(a.classify(u, v), Some(expected))
    let mut with_edge = -1
    let mut without_edge = -1
    for choice in all {
      if (choice & mask) != choice {
        continue
      }
      if (choice & bit) != 0 {
        if choice.popcnt() > with_edge {
          with_edge = choice.popcnt()
        }
      } else if choice.popcnt() > without_edge {
        without_edge = choice.popcnt()
      }
    }
    for required in [true, false] {
      let rule : @matchscope.Constraint = if required {
        Require(u, v)
      } else {
        Exclude(u, v)
      }
      let p = a.constrain(rule).unwrap()
      assert_true(g.verify(p, rule~))
      let solution = matching_mask(p.matching, l, r)
      assert_true(all.contains(solution))
      assert_eq(solution & mask, solution)
      assert_eq((solution & bit) != 0, required)
      assert_eq(
        solution.popcnt(),
        if required {
          with_edge
        } else {
          without_edge
        },
      )
      check_ids(p.cover.left, l)
      check_ids(p.cover.right, r)
      for edge in input {
        let (x, y) = edge
        if (required && (x == u || y == v)) || (!required && edge == (u, v)) {
          continue
        }
        assert_true(p.cover.left.contains(x) || p.cover.right.contains(y))
      }
    }
    match a.alternative(u, v) {
      None => assert_true(expected != Flexible)
      Some(pairs) => {
        assert_true(expected == Flexible)
        let other = matching_mask(pairs, l, r)
        assert_true(best.contains(other))
        assert_true((other & bit) != (reference & bit))
      }
    }
  }
  check_shortage(a.left_shortage(), l, r, a.size, input, flip=false)
  check_shortage(a.right_shortage(), r, l, a.size, input, flip=true)
}

///|
test "all 74963 bipartite graphs with up to four vertices per side" {
  let mut checked = 0
  let mut candidates = 0
  let mut vertices = 0
  let mut missing = 0
  for l in 0..<=4 {
    for r in 0..<=4 {
      let all = complete_matchings(l, r)
      for mask in 0..<(1 << (l * r)) {
        errdefer println(
          "failed graph: left=\{l}, right=\{r}, row-major mask=\{mask}",
        )
        check_graph(l, r, mask, all)
        checked += 1
        candidates += mask.popcnt()
        vertices += l + r
        missing += l * r - mask.popcnt()
      }
    }
  }
  assert_eq(checked, 74963)
  assert_eq(candidates, 578305)
  assert_eq(vertices, 588752)
  assert_eq(missing, 578305)
}
