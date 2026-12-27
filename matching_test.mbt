///|
test "a flexible job must move to leave the only compatible runner free" {
  let g = @matchscope.graph(2, 2, [(1, 0), (0, 1), (0, 0), (1, 0)]).unwrap()
  assert_eq(g.maximum(), [(0, 1), (1, 0)])
}

///|
test "empty and isolated vertices" {
  assert_eq(@matchscope.graph(0, 5, []).unwrap().maximum(), [])
  assert_eq(@matchscope.graph(3, 0, []).unwrap().maximum(), [])
  assert_eq(@matchscope.graph(3, 1, [(1, 0), (2, 0)]).unwrap().maximum(), [
    (1, 0),
  ])
}

///|
test "reject invalid dimensions and identify the first invalid input" {
  guard @matchscope.graph(-1, 0, []) is Err(InvalidSize(-1, 0)) else {
    fail("size")
  }
  guard @matchscope.graph(1, 2, [(0, 1), (0, 2)]) is Err(InvalidEdge(1, 0, 2)) else {
    fail("edge")
  }
}
