///|
/// Membership among all maximum-cardinality matchings.
#derive(Eq, Debug)
pub(all) enum Status {
  Forced
  Flexible
  Forbidden
}

///|
/// A snapshot of the analysis. All array-valued accessors return fresh arrays.
pub struct Report {
  size : Int32
  priv g : Graph
  priv m : Matching
  priv arcs : Array[Array[Int32]]
  priv component : Array[Int32]
  priv from_source : Array[Int32]
  priv to_sink : Array[Int32]
}

///|
/// Solve once, then index cycle membership and both reachability sets.
/// The source and sink close even alternating paths into cycles, including
/// paths in rectangular graphs where perfect matchings do not exist.
pub fn Graph::analyze(self : Graph) -> Report {
  let m = self.solve()
  let network = self.residual(m)
  let source = self.left + self.right
  let mut size = 0
  for v in m.l {
    if v >= 0 {
      size += 1
    }
  }
  {
    size,
    g: self,
    m,
    arcs: network.out,
    component: network.components(),
    from_source: predecessors(network.out, source),
    to_sink: predecessors(network.incoming, source + 1),
  }
}

///|
/// The reference maximum matching. Pairs are sorted by left ID.
pub fn Report::matching(self : Report) -> Array[(Int32, Int32)] {
  pairs(self.m.l)
}

///|
fn Report::status(self : Report, u : Int32, v : Int32) -> Status {
  if self.component[u] == self.component[self.g.left + v] {
    Flexible
  } else if self.m.l[u] == v {
    Forced
  } else {
    Forbidden
  }
}

///|
/// Look up a candidate. Missing edges and invalid IDs return None.
/// Forbidden is reserved for an edge present in the input.
pub fn Report::classify(self : Report, u : Int32, v : Int32) -> Status? {
  if !self.g.has_edge(u, v) {
    return None
  }
  Some(self.status(u, v))
}

///|
/// Each distinct candidate exactly once, ordered by left ID then right ID.
pub fn Report::edges(self : Report) -> Array[(Int32, Int32, Status)] {
  let result = []
  for u in 0..<self.g.left {
    for v in self.g.rows[u] {
      result.push((u, v, self.status(u, v)))
    }
  }
  result
}

///|
/// For a flexible candidate, find a maximum matching that reverses the
/// candidate's membership relative to matching(). Otherwise return None.
pub fn Report::alternative(
  self : Report,
  u : Int32,
  v : Int32,
) -> Array[(Int32, Int32)]? {
  guard self.classify(u, v) is Some(Flexible) else { return None }
  Some(self.exchange(u, v))
}

///|
fn Report::exchange(
  self : Report,
  u : Int32,
  v : Int32,
) -> Array[(Int32, Int32)] {
  let right = self.g.left + v
  let (tail, head) = if self.m.l[u] == v { (right, u) } else { (u, right) }
  self.flip_cycle(tail, head)
}

///|
/// The supplied arc may belong to a candidate, the source or the sink.
/// Its endpoints must share a component, so a simple return path exists.
fn Report::flip_cycle(
  self : Report,
  tail : Int32,
  head : Int32,
) -> Array[(Int32, Int32)] {
  let parent = predecessors(self.arcs, head, stop=tail)
  let next = self.m.l.copy()
  let source = self.g.left + self.g.right
  let mut a = tail
  let mut b = head
  while true {
    // Only outgoing arcs of left vertices matter to the new partner map.
    // A move to the source releases the current left vertex.
    if a < self.g.left {
      next[a] = if b == source { -1 } else { b - self.g.left }
    }
    if a == head {
      break
    }
    b = a
    a = parent[b]
  }
  pairs(next)
}
