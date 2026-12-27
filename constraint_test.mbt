///|
test "requiring a forbidden assignment costs one pair, with an independent upper bound" {
  let g = @matchscope.graph(3, 2, [(0, 0), (1, 0), (2, 0), (2, 1)]).unwrap()
  let a = g.analyze()
  assert_true(g.verify(a.proof()))
  let p = a.constrain(Require(2, 0)).unwrap()
  assert_eq(p.matching, [(2, 0)])
  assert_true(g.verify(p, rule=Require(2, 0)))
  assert_false(g.verify(p))
  assert_false(g.verify(p, rule=Exclude(2, 0)))
  let skip = a.constrain(Exclude(2, 1)).unwrap()
  assert_eq(skip.matching.length(), 1)
  assert_true(g.verify(skip, rule=Exclude(2, 1)))
  assert_true(a.constrain(Require(0, 1)) is None)
  assert_false(g.verify(skip, rule=Require(-1, 1)))
}

///|
test "reject damaged matching, malformed IDs, invalid cover and wrong reservation" {
  let g = @matchscope.graph(2, 2, [(0, 0), (1, 1)]).unwrap()
  let a = g.analyze()
  let p = a.proof()
  p.matching[0] = (0, 1)
  assert_false(g.verify(p))
  p.matching[0] = (0, -1)
  assert_false(g.verify(p))
  p.matching[0] = (1, 1)
  assert_false(g.verify(p))
  p.matching[0] = (-1, 0)
  assert_false(g.verify(p))
  p.matching[0] = (2, 0)
  assert_false(g.verify(p))
  p.matching[0] = (0, 2)
  assert_false(g.verify(p))
  p.matching[0] = (0, 0)
  p.cover.left[1] = 0
  assert_false(g.verify(p))
  p.cover.left[1] = 1
  p.cover.right.push(2)
  assert_false(g.verify(p))
  p.cover.right[0] = 1
  assert_false(g.verify(p))
  p.cover.left.clear()
  p.cover.left.push(1)
  assert_false(g.verify(p))
  let q = a.constrain(Require(0, 0)).unwrap()
  q.cover.left[0] = 0
  assert_false(g.verify(q, rule=Require(0, 0)))
}

///|
test "a matching may not reuse a right vertex even if all edges exist" {
  let g = @matchscope.graph(2, 2, [(0, 0), (1, 1), (1, 0)]).unwrap()
  let p = g.analyze().proof()
  p.matching[1] = (1, 0)
  assert_false(g.verify(p))
}
