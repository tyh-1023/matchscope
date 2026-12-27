///|
test "mandatory vertices can have no mandatory partners" {
  let g = @matchscope.graph(2, 2, [(0, 0), (0, 1), (1, 0), (1, 1)]).unwrap()
  let a = g.analyze()
  assert_true(a.edges().all(edge => edge.2 == Flexible))
  for i in 0..<2 {
    let left = a.participation_proof(Left(i)).unwrap()
    let right = a.participation_proof(Right(i)).unwrap()
    assert_eq(left.status, AlwaysMatched)
    assert_eq(right.status, AlwaysMatched)
    assert_true(g.verify_participation(left, Left(i)))
    assert_true(g.verify_participation(right, Right(i)))
    assert_true(left.optimum.cover.left.contains(i))
    assert_true(right.optimum.cover.right.contains(i))
    // The left cover proves optimality, but does not witness this right ID.
    assert_false(g.verify_participation(left, Right(i)))
    assert_false(g.verify_participation(right, Left(i)))
  }
}

///|
test "free and currently matched vertices on either side can exchange places" {
  let g = @matchscope.graph(4, 4, [(0, 0), (1, 0), (2, 1), (2, 2)]).unwrap()
  let a = g.analyze()
  assert_eq(a.matching(), [(0, 0), (2, 1)])
  for i in 0..<2 {
    let x = a.participation_proof(Left(i)).unwrap()
    let y = a.participation_proof(Right(i + 1)).unwrap()
    assert_eq(x.alternative, Some([(1, 0), (2, 1)]))
    assert_eq(y.alternative, Some([(0, 0), (2, 2)]))
    assert_true(g.verify_participation(x, Left(i)))
    assert_true(g.verify_participation(y, Right(i + 1)))
  }
  assert_eq(a.participation(Left(2)), Some(AlwaysMatched))
  assert_eq(a.participation(Right(0)), Some(AlwaysMatched))
  assert_eq(a.participation(Left(3)), Some(NeverMatched))
  assert_eq(a.participation(Right(3)), Some(NeverMatched))
  let invalid : Array[@matchscope.Vertex] = [
    Left(-1),
    Right(-1),
    Left(4),
    Right(4),
  ]
  for vertex in invalid {
    assert_eq(a.participation(vertex), None)
    assert_eq(a.participation_proof(vertex), None)
    assert_false(
      g.verify_participation(a.participation_proof(Left(0)).unwrap(), vertex),
    )
  }
}

///|
test "reject forged participation, repeated optima and mutated alternatives" {
  let g = @matchscope.graph(3, 2, [(0, 0), (1, 0)]).unwrap()
  let a = g.analyze()
  let p = a.participation_proof(Left(0)).unwrap()
  let isolated = a.participation_proof(Left(2)).unwrap()
  assert_true(g.verify_participation(isolated, Left(2)))
  assert_false(g.verify_participation(isolated, Left(1)))
  assert_false(g.verify_participation(isolated, Right(0)))
  assert_false(g.verify_participation({ ..p, alternative: None, }, Left(0)))
  assert_false(g.verify_participation({ ..p, status: AlwaysMatched, }, Left(0)))
  assert_false(
    g.verify_participation({ ..p, alternative: Some(a.matching()), }, Left(0)),
  )
  p.alternative.unwrap().clear()
  assert_false(g.verify_participation(p, Left(0)))
  p.optimum.cover.right.clear()
  assert_false(g.verify_participation(p, Left(0)))
  assert_true(
    g.verify_participation(a.participation_proof(Left(0)).unwrap(), Left(0)),
  )
}

///|
test "a vertex witness can move a whole chain of partners iteratively" {
  let n = 20000
  let input = []
  for u in 0..<n {
    input.push((u, u))
    input.push((u, u + 1))
  }
  let g = @matchscope.graph(n, n + 1, input).unwrap()
  let p = g.analyze().participation_proof(Right(0)).unwrap()
  assert_true(g.verify_participation(p, Right(0)))
  let other = p.alternative.unwrap()
  for i in 0..<n {
    assert_eq(other[i], (i, i + 1))
  }
}

///|
/// Applied to every vertex of every graph in exhaustive_test.mbt.
fn check_participation(
  g : @matchscope.Graph,
  a : @matchscope.Report,
  vertex : @matchscope.Vertex,
  best : Array[Int32],
  reference : Int32,
) -> Unit raise {
  let mut incident = 0
  match vertex {
    Left(u) =>
      for v in 0..<g.right {
        incident = incident | (1 << (u * g.right + v))
      }
    Right(v) =>
      for u in 0..<g.left {
        incident = incident | (1 << (u * g.right + v))
      }
  }
  let expected : @matchscope.Participation = if best.all(mask => {
      (mask & incident) != 0
    }) {
    AlwaysMatched
  } else if best.all(mask => (mask & incident) == 0) {
    NeverMatched
  } else {
    SometimesMatched
  }
  let p = a.participation_proof(vertex).unwrap()
  assert_eq(a.participation(vertex), Some(expected))
  assert_eq(p.status, expected)
  assert_true(g.verify_participation(p, vertex))
  assert_eq(matching_mask(p.optimum.matching, g.left, g.right), reference)
  match p.alternative {
    None => assert_true(expected != SometimesMatched)
    Some(other) => {
      assert_eq(expected, SometimesMatched)
      let mask = matching_mask(other, g.left, g.right)
      assert_true(best.contains(mask))
      assert_true(((reference & incident) == 0) != ((mask & incident) == 0))
    }
  }
}
