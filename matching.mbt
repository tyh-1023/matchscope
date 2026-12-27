///|
priv struct Matching {
  l : Array[Int32]
  r : Array[Int32]
}

///|
/// Layer left vertices by the number of matched edges from a free root.
/// Return the number of unmatched edges on the shortest augmenting path.
fn Graph::layers(self : Graph, m : Matching, dist : Array[Int32]) -> Int32 {
  let queue = []
  for u in 0..<self.left {
    if m.l[u] < 0 {
      dist[u] = 0
      queue.push(u)
    } else {
      dist[u] = -1
    }
  }
  let mut head = 0
  let mut limit = -1
  while head < queue.length() {
    let u = queue[head]
    head += 1
    if limit >= 0 && dist[u] >= limit {
      break
    }
    for v in self.rows[u] {
      let next = m.r[v]
      if next < 0 {
        limit = dist[u] + 1
      } else if dist[next] < 0 {
        dist[next] = dist[u] + 1
        queue.push(next)
      }
    }
  }
  limit
}

///|
/// The stack holds only left vertices. Each child's current partner is
/// the right vertex between it and its parent, even while backtracking.
fn Graph::augment(
  self : Graph,
  m : Matching,
  dist : Array[Int32],
  cursor : Array[Int32],
  limit : Int32,
  root : Int32,
) -> Unit {
  let path = [root]
  while path.length() > 0 {
    let u = path[path.length() - 1]
    if cursor[u] == self.rows[u].length() {
      dist[u] = -1
      ignore(path.pop())
      continue
    }
    let v = self.rows[u][cursor[u]]
    cursor[u] += 1
    let next = m.r[v]
    if next < 0 && dist[u] + 1 == limit {
      let mut dest = v
      for i = path.length() - 1; i >= 0; i = i - 1 {
        let x = path[i]
        let prev = m.l[x]
        m.l[x] = dest
        m.r[dest] = x
        dist[x] = -1
        dest = prev
      }
      return
    }
    if next >= 0 && dist[next] == dist[u] + 1 && dist[next] < limit {
      path.push(next)
    }
  }
}

///|
fn Graph::solve(self : Graph) -> Matching {
  let m = { l: Array::make(self.left, -1), r: Array::make(self.right, -1), }
  let dist = Array::make(self.left, -1)
  while true {
    let limit = self.layers(m, dist)
    if limit < 0 {
      break
    }
    let cursor = Array::make(self.left, 0)
    for root in 0..<self.left {
      if dist[root] == 0 {
        self.augment(m, dist, cursor, limit, root)
      }
    }
  }
  m
}

///|
fn pairs(left : Array[Int32]) -> Array[(Int32, Int32)] {
  let result = []
  for u, v in left {
    if v >= 0 {
      result.push((u, v))
    }
  }
  result
}

///|
/// One deterministic maximum-cardinality matching, in ascending left ID.
pub fn Graph::maximum(self : Graph) -> Array[(Int32, Int32)] {
  pairs(self.solve().l)
}
