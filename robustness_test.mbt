///|
test "snapshots do not expose or retain mutable client arrays" {
  let input = [(1, 0), (0, 0), (0, 1), (1, 1), (1, 1)]
  let g = @matchscope.graph(2, 2, input).unwrap()
  input.clear()
  let a = g.analyze()
  a.edges().clear()
  a.matching().clear()
  a.alternative(0, 0).unwrap().clear()
  a.minimum_cover().left.clear()
  assert_eq(a.edges(), [
    (0, 0, Flexible),
    (0, 1, Flexible),
    (1, 0, Flexible),
    (1, 1, Flexible),
  ])
  assert_eq(a.matching(), [(0, 0), (1, 1)])
  assert_eq(a.alternative(0, 0), Some([(0, 1), (1, 0)]))
  assert_eq(a.minimum_cover().left, [0, 1])
  assert_eq(g.maximum(), a.matching())
}

///|
test "invalid bounds fail before allocation and preserve original input position" {
  guard @matchscope.graph(2147483645, 1, []) is Err(InvalidSize(_, _)) else {
    fail("two auxiliary nodes require space")
  }
  guard @matchscope.graph(1, -1, []) is Err(InvalidSize(_, _)) else {
    fail("negative size")
  }
  guard @matchscope.graph(2, 1, [(1, 0), (1, 0), (-1, 0), (2, 0)])
    is Err(InvalidEdge(2, -1, 0)) else {
    fail("original index")
  }
  guard @matchscope.graph(1, 1, [(0, -1)]) is Err(InvalidEdge(0, 0, -1)) else {
    fail("negative right")
  }
  guard @matchscope.graph(1, 1, [(1, 0)]) is Err(InvalidEdge(0, 1, 0)) else {
    fail("left overflow")
  }
}

///|
test "a 20000-step augmenting path does not consume a recursive call stack" {
  let n = 20000
  let input = []
  for i in 0..<(n - 1) {
    input.push((i, i))
    input.push((i, i + 1))
  }
  input.push((n - 1, 0))
  let a = @matchscope.graph(n, n, input).unwrap().analyze()
  assert_eq(a.size, n)
  for i in 0..<(n - 1) {
    assert_true(a.classify(i, i) is Some(Forbidden))
    assert_true(a.classify(i, i + 1) is Some(Forced))
  }
  assert_true(a.classify(n - 1, 0) is Some(Forced))
}

///|
test "an exchange can move 20000 partners without recursion" {
  let n = 20000
  let input = []
  for i in 0..<n {
    input.push((i, i))
    input.push((i, i + 1))
  }
  let a = @matchscope.graph(n, n + 1, input).unwrap().analyze()
  let other = a.alternative(0, 0).unwrap()
  assert_eq(other.length(), n)
  for i in 0..<n {
    assert_eq(other[i], (i, i + 1))
  }
}
