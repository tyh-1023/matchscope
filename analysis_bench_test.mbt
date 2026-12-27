///|
test "analyze 10000 vertices per side, 20000 candidates" (it : @bench.T) {
  let n = 10000
  let input = []
  for i in 0..<n {
    input.push((i, i))
    input.push((i, (i + 1) % n))
  }
  let g = @matchscope.graph(n, n, input).unwrap()
  it.bench(fn() { it.keep(g.analyze()) })
}

///|
test "analyze complete 200 by 200 graph" (it : @bench.T) {
  let n = 200
  let input = Array::makei(n * n, i => (i / n, i % n))
  let g = @matchscope.graph(n, n, input).unwrap()
  it.bench(fn() { it.keep(g.analyze()) })
}

///|
test "witness for 10000 replacements, report already built" (it : @bench.T) {
  let n = 10000
  let input = []
  for i in 0..<n {
    input.push((i, i))
    input.push((i, i + 1))
  }
  let a = @matchscope.graph(n, n + 1, input).unwrap().analyze()
  it.bench(fn() { it.keep(a.alternative(0, 0)) })
}
