///|
test "ambiguous receipts can exchange orders while a third receipt is forced" {
  let a = @matchscope.graph(3, 3, [(0, 0), (0, 1), (1, 0), (1, 1), (2, 2)])
    .unwrap()
    .analyze()
  assert_eq(a.size, 3)
  assert_eq(a.matching(), [(0, 0), (1, 1), (2, 2)])
  assert_eq(a.alternative(0, 0), Some([(0, 1), (1, 0), (2, 2)]))
  assert_eq(a.alternative(1, 0), Some([(0, 1), (1, 0), (2, 2)]))
  assert_true(a.classify(2, 2) is Some(Forced))
  assert_true(a.alternative(2, 2) is None)
  assert_true(a.classify(0, 2) is None)
  assert_true(a.left_shortage() is None)
  assert_true(a.right_shortage() is None)
}

///|
test "two GPU jobs compete for one runner" {
  let a = @matchscope.graph(3, 2, [(0, 0), (1, 0), (2, 0), (2, 1)])
    .unwrap()
    .analyze()
  assert_eq(a.size, 2)
  assert_eq(a.edges(), [
    (0, 0, Flexible),
    (1, 0, Flexible),
    (2, 0, Forbidden),
    (2, 1, Forced),
  ])
  assert_eq(a.alternative(1, 0), Some([(1, 0), (2, 1)]))
  assert_true(a.alternative(2, 0) is None)
  assert_eq(a.minimum_cover().left, [2])
  assert_eq(a.minimum_cover().right, [0])
  let w = a.left_shortage().unwrap()
  assert_eq(w.demand, [0, 1])
  assert_eq(w.neighbors, [0])
  assert_eq(w.deficit, 1)
  assert_true(a.right_shortage() is None)
}

///|
test "a spare right vertex permits an exchange without any alternating cycle in the input" {
  let a = @matchscope.graph(2, 3, [(0, 0), (0, 1), (1, 1), (1, 2)])
    .unwrap()
    .analyze()
  assert_eq(a.alternative(0, 0), Some([(0, 1), (1, 2)]))
  assert_eq(a.right_shortage().unwrap().neighbors, [0, 1])
  assert_eq(a.right_shortage().unwrap().demand, [0, 1, 2])
  assert_true(a.classify(-1, 0) is None)
  assert_true(a.classify(2, 0) is None)
  assert_true(a.classify(0, -1) is None)
  assert_true(a.classify(0, 3) is None)
}
