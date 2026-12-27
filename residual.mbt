///|
/// Standard unit-capacity matching network. Reverse every used arc.
/// Real vertices are [0, left) and [left, left + right), then source and sink.
priv struct Residual {
  out : Array[Array[Int32]]
  incoming : Array[Array[Int32]]
}

///|
fn Residual::add(self : Residual, u : Int32, v : Int32) -> Unit {
  self.out[u].push(v)
  self.incoming[v].push(u)
}

///|
fn Graph::residual(self : Graph, m : Matching) -> Residual {
  let source = self.left + self.right
  let sink = source + 1
  let network : Residual = {
    out: Array::makei(sink + 1, _ => []),
    incoming: Array::makei(sink + 1, _ => []),
  }
  for u in 0..<self.left {
    if m.l[u] < 0 {
      network.add(source, u)
    } else {
      network.add(u, source)
    }
    for v in self.rows[u] {
      if m.l[u] == v {
        network.add(self.left + v, u)
      } else {
        network.add(u, self.left + v)
      }
    }
  }
  for v in 0..<self.right {
    let x = self.left + v
    if m.r[v] < 0 {
      network.add(x, sink)
    } else {
      network.add(sink, x)
    }
  }
  network
}

///|
/// Store each DFS frame's next arc explicitly so even long chains fit.
fn Residual::components(self : Residual) -> Array[Int32] {
  let n = self.out.length()
  let cursor = Array::make(n, -1)
  let finished = []
  let stack = []
  for root in 0..<n {
    if cursor[root] >= 0 {
      continue
    }
    stack.push(root)
    cursor[root] = 0
    while stack.length() > 0 {
      let u = stack[stack.length() - 1]
      if cursor[u] == self.out[u].length() {
        finished.push(u)
        ignore(stack.pop())
      } else {
        let v = self.out[u][cursor[u]]
        cursor[u] += 1
        if cursor[v] < 0 {
          cursor[v] = 0
          stack.push(v)
        }
      }
    }
  }
  let label = Array::make(n, -1)
  for i = n - 1; i >= 0; i = i - 1 {
    let root = finished[i]
    if label[root] >= 0 {
      continue
    }
    label[root] = root
    stack.push(root)
    while stack.length() > 0 {
      let u = stack.pop().unwrap()
      for v in self.incoming[u] {
        if label[v] < 0 {
          label[v] = root
          stack.push(v)
        }
      }
    }
  }
  label
}

///|
/// The root points to itself. All unreachable vertices keep -1.
fn predecessors(
  arcs : Array[Array[Int32]],
  root : Int32,
  stop~ : Int32 = -1,
) -> Array[Int32] {
  let parent = Array::make(arcs.length(), -1)
  let queue = [root]
  let mut head = 0
  parent[root] = root
  while head < queue.length() {
    let u = queue[head]
    head += 1
    for v in arcs[u] {
      if parent[v] >= 0 {
        continue
      }
      parent[v] = u
      if v == stop {
        return parent
      }
      queue.push(v)
    }
  }
  parent
}
