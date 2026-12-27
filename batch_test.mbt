///|
test "two individually free exclusions can eliminate a whole row" {
  let g = @matchscope.graph(2, 2, [(0, 0), (0, 1), (1, 0), (1, 1)]).unwrap()
  let a = g.analyze()
  let rules : Array[@matchscope.Constraint] = [Exclude(0, 0), Exclude(0, 1)]
  for rule in rules {
    assert_eq(a.constrain(rule).unwrap().matching.length(), 2)
  }
  let p = g.constrain_all(rules).unwrap()
  assert_eq(p.matching, [(1, 0)])
  assert_eq(p.cover.left, [1])
  assert_true(g.verify_all(p, rules))
  assert_false(g.verify(p))
  assert_false(g.verify_all(a.proof(), rules))
  assert_eq(g.constrain_all([]).unwrap(), a.proof())
  assert_true(g.verify_all(a.proof(), []))
  p.matching.clear()
  p.cover.left.clear()
  assert_false(g.verify_all(p, rules))
  assert_eq(g.maximum(), [(0, 0), (1, 1)])
}

///|
test "duplicate rules are idempotent, reserved vertices cannot enter the cover" {
  let g = @matchscope.graph(4, 4, [
    (0, 0),
    (1, 0),
    (1, 1),
    (2, 2),
    (3, 2),
    (3, 3),
  ]).unwrap()
  let rules : Array[@matchscope.Constraint] = [
    Require(1, 0),
    Exclude(1, 1),
    Require(3, 2),
  ]
  let p = g.constrain_all(rules).unwrap()
  assert_eq(g.maximum().length(), 4)
  assert_eq(p.matching, [(1, 0), (3, 2)])
  assert_eq(p.cover.left, [])
  assert_eq(p.cover.right, [])
  let repeated : Array[@matchscope.Constraint] = [
    Exclude(1, 1),
    Require(3, 2),
    Require(1, 0),
    Require(3, 2),
    Exclude(1, 1),
  ]
  assert_true(g.verify_all(p, repeated))
  assert_eq(g.constrain_all(repeated), Ok(p))
  let q = g.constrain_all([Require(1, 0), Exclude(3, 2)]).unwrap()
  assert_true(g.verify_all(q, [Require(1, 0), Exclude(3, 2)]))
  q.cover.left[0] = 1
  assert_false(g.verify_all(q, [Require(1, 0), Exclude(3, 2)]))
  q.cover.left.remove(0) |> ignore
  q.cover.right.push(0)
  assert_false(g.verify_all(q, [Require(1, 0), Exclude(3, 2)]))
}

///|
test "rule errors name the first failing decision and its earliest conflict" {
  let g = @matchscope.graph(2, 3, [(0, 0), (1, 0), (0, 1), (1, 1)]).unwrap()
  assert_eq(
    g.constrain_all([Require(0, 0), Exclude(0, 1), Require(0, 2)]),
    Err(UnknownCandidate(2, 0, 2)),
  )
  assert_eq(g.constrain_all([Exclude(-1, 0)]), Err(UnknownCandidate(0, -1, 0)))
  assert_eq(g.constrain_all([Require(2, 0)]), Err(UnknownCandidate(0, 2, 0)))
  assert_eq(g.constrain_all([Require(0, -1)]), Err(UnknownCandidate(0, 0, -1)))
  assert_eq(
    g.constrain_all([Require(0, 0), Require(0, 0), Exclude(0, 0)]),
    Err(ConflictingRules(0, 2)),
  )
  assert_eq(
    g.constrain_all([Exclude(0, 0), Exclude(0, 0), Require(0, 0)]),
    Err(ConflictingRules(0, 2)),
  )
  assert_eq(
    g.constrain_all([Require(1, 0), Require(0, 1), Exclude(0, 0), Require(0, 0)]),
    Err(ConflictingRules(0, 3)),
  )
  assert_eq(
    g.constrain_all([Exclude(0, 0), Require(1, 0), Require(0, 1), Require(0, 0)]),
    Err(ConflictingRules(0, 3)),
  )
  assert_false(
    g.verify_all(g.analyze().proof(), [Require(0, 0), Require(0, 1)]),
  )
  assert_false(g.verify_all(g.analyze().proof(), [Exclude(0, 2)]))
}

///|
/// Two bits per pair: absent, available, required, excluded. The oracle
/// scans every matching of the complete graph, including the empty one.
fn check_batch(
  l : Int32,
  r : Int32,
  state : Int32,
  all : Array[Int32],
) -> Unit raise {
  let input = []
  let rules : Array[@matchscope.Constraint] = []
  let mut allowed = 0
  let mut required = 0
  for index in 0..<(l * r) {
    let decision = (state >> (2 * index)) & 3
    if decision == 0 {
      continue
    }
    let u = index / r
    let v = index % r
    input.push((u, v))
    if decision == 3 {
      rules.push(Exclude(u, v))
    } else {
      allowed = allowed | (1 << index)
      if decision == 2 {
        rules.push(Require(u, v))
        required = required | (1 << index)
      }
    }
  }
  let mut best = -1
  for mask in all {
    if (mask & allowed) == mask && (mask & required) == required {
      best = if mask.popcnt() > best { mask.popcnt() } else { best }
    }
  }
  let g = @matchscope.graph(l, r, input).unwrap()
  match g.constrain_all(rules) {
    Err(ConflictingRules(i, j)) => {
      assert_eq(best, -1)
      assert_true(i < j)
      guard rules[i] is Require(a, b) else { fail("expected reservation") }
      guard rules[j] is Require(x, y) else { fail("expected reservation") }
      assert_true(a == x || b == y)
    }
    Err(UnknownCandidate(_, _, _)) => fail("all rules use input edges")
    Ok(p) => {
      assert_eq(p.matching.length(), best)
      assert_true(g.verify_all(p, rules))
      let chosen = matching_mask(p.matching, l, r)
      assert_true(all.contains(chosen))
      assert_eq(chosen & allowed, chosen)
      assert_eq(chosen & required, required)
      check_ids(p.cover.left, l)
      check_ids(p.cover.right, r)
      assert_eq(
        p.cover.left.length() + p.cover.right.length(),
        best - required.popcnt(),
      )
      let mut fixed_l = 0
      let mut fixed_r = 0
      for rule in rules {
        if rule is Require(u, v) {
          assert_false(p.cover.left.contains(u) || p.cover.right.contains(v))
          fixed_l = fixed_l | (1 << u)
          fixed_r = fixed_r | (1 << v)
        }
      }
      for pair in input {
        let (u, v) = pair
        if (allowed & (1 << (u * r + v))) != 0 &&
          (fixed_l & (1 << u)) == 0 &&
          (fixed_r & (1 << v)) == 0 {
          assert_true(p.cover.left.contains(u) || p.cover.right.contains(v))
        }
      }
    }
  }
}

///|
test "all 270763 graphs with simultaneous decisions up to three vertices per side" {
  let mut checked = 0
  for l in 0..<=3 {
    for r in 0..<=3 {
      let all = complete_matchings(l, r)
      for state in 0..<(1 << (2 * l * r)) {
        errdefer println("failed rules: left=\{l}, right=\{r}, state=\{state}")
        check_batch(l, r, state, all)
        checked += 1
      }
    }
  }
  assert_eq(checked, 270763)
}
