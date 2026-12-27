///|
test "both endpoints can be occupied before a capacity-increasing addition" {
  let g = @matchscope.graph(3, 3, [(0, 0), (1, 0), (2, 1), (2, 2)]).unwrap()
  let a = g.analyze()
  assert_eq(a.matching(), [(0, 0), (2, 1)])
  let options = a.repair_options()
  assert_eq(options.left, [0, 1])
  assert_eq(options.right, [1, 2])
  assert_eq(options.count, 4L)
  let p = a.repair(0, 1).unwrap()
  assert_eq(p.added, (0, 1))
  assert_eq(p.matching, [(0, 1), (1, 0), (2, 2)])
  assert_true(g.verify_repair(p))
  assert_false(a.can_repair(0, 0))
  assert_false(a.can_repair(2, 0))
  assert_true(a.repair(2, 0) is None)
  assert_true(a.repair(-1, 1) is None)
  assert_true(a.repair(0, -1) is None)
  assert_true(a.repair(3, 1) is None)
  assert_true(a.repair(0, 3) is None)
  options.left.clear()
  options.right.clear()
  p.matching.clear()
  p.original_cover.left.clear()
  assert_eq(a.repair_options().count, 4L)
  assert_true(g.verify_repair(a.repair(0, 1).unwrap()))
  assert_eq(a.matching(), g.maximum())
}

///|
test "no single addition can help when one side is already saturated" {
  let a = @matchscope.graph(2, 1, [(0, 0), (1, 0)]).unwrap().analyze()
  assert_eq(a.repair_options().count, 0L)
  assert_eq(a.repair_options().left, [])
  assert_eq(a.repair_options().right, [])
  let b = @matchscope.graph(0, 3, []).unwrap().analyze()
  assert_eq(b.repair_options().right, [])
}

///|
test "forged repairs cannot use a second missing edge or reuse an endpoint" {
  let g = @matchscope.graph(4, 4, [(0, 0), (1, 0), (2, 1), (2, 2)]).unwrap()
  let a = g.analyze()
  let p = a.repair(0, 1).unwrap()
  assert_true(g.verify_repair(p))
  assert_false(g.verify_repair({ ..p, added: (0, 0), }))
  assert_false(g.verify_repair({ ..p, added: (1, 2), }))
  assert_false(g.verify_repair({ ..p, added: (-1, 1), }))
  assert_false(g.verify_repair({ ..p, added: (0, 4), }))
  let bad : Array[(Int32, Int32)] = [(0, 1), (2, 1), (0, 0), (3, 3)]
  for pair in bad {
    let changed = p.matching.copy()
    changed.push(pair)
    assert_false(g.verify_repair({ ..p, matching: changed, }))
  }
  p.original_cover.right.clear()
  assert_false(g.verify_repair(p))
  assert_true(g.verify_repair(a.repair(3, 3).unwrap()))
}

///|
test "a sparse graph may have more than two billion repairs" {
  let g = @matchscope.graph(50000, 50000, []).unwrap()
  let a = g.analyze()
  let options = a.repair_options()
  assert_eq(options.count, 2500000000L)
  assert_eq(options.left.length(), 50000)
  assert_eq(options.right.length(), 50000)
  assert_true(g.verify_repair(a.repair(49999, 49999).unwrap()))
}

///|
test "the new candidate joins two long disjoint alternating paths" {
  let n = 10000
  let input = []
  for i in 0..<n {
    input.push((i, i))
    input.push((i + 1, i))
    input.push((n + 1 + i, n + i))
    input.push((n + 1 + i, n + 1 + i))
  }
  let g = @matchscope.graph(2 * n + 1, 2 * n + 1, input).unwrap()
  let a = g.analyze()
  let p = a.repair(0, n).unwrap()
  assert_true(g.verify_repair(p))
  assert_eq(p.matching[0], (0, n))
  for i in 0..<n {
    assert_eq(p.matching[i + 1], (i + 1, i))
    assert_eq(p.matching[n + 1 + i], (n + 1 + i, n + 1 + i))
  }
}

///|
/// From every matching of size k+1, retain those missing exactly one
/// candidate in the input. Their missing bits are precisely the repairs.
fn check_repairs(
  g : @matchscope.Graph,
  a : @matchscope.Report,
  input : Int32,
  all : Array[Int32],
) -> Unit raise {
  let mut expected = 0
  for choice in all {
    if choice.popcnt() == a.size + 1 {
      let missing = choice ^ (choice & input)
      if missing.popcnt() == 1 {
        expected = expected | missing
      }
    }
  }
  let options = a.repair_options()
  check_ids(options.left, g.left)
  check_ids(options.right, g.right)
  assert_eq(options.count, expected.popcnt().to_int64())
  assert_eq(options.left.length() * options.right.length(), expected.popcnt())
  assert_eq(options.left.is_empty(), options.right.is_empty())
  for u in 0..<g.left {
    for v in 0..<g.right {
      let bit = 1 << (u * g.right + v)
      let helps = (expected & bit) != 0
      assert_eq(a.can_repair(u, v), helps)
      assert_eq(options.left.contains(u) && options.right.contains(v), helps)
      match a.repair(u, v) {
        None => assert_false(helps)
        Some(p) => {
          assert_true(helps)
          assert_eq(p.added, (u, v))
          assert_true(g.verify_repair(p))
          let after = matching_mask(p.matching, g.left, g.right)
          assert_true(all.contains(after))
          assert_eq(after.popcnt(), a.size + 1)
          assert_eq(after ^ (after & input), bit)
        }
      }
    }
  }
}
