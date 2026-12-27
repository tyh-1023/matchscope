///|
/// One decision about a candidate present in the graph.
#derive(Eq, Debug)
pub(all) enum Constraint {
  Require(Int32, Int32)
  Exclude(Int32, Int32)
}

///|
/// The matching always includes all assigned pairs. A cover certifies
/// optimality on the remaining graph after all given decisions are applied.
/// For Require(u, v), remove both reserved endpoints before covering.
/// For Exclude(u, v), remove just that edge.
#derive(Eq, Debug)
pub(all) struct Proof {
  matching : Array[(Int32, Int32)]
  cover : Cover
}

///|
fn Constraint::parts(self : Constraint) -> (Int32, Int32, Bool) {
  match self {
    Require(u, v) => (u, v, true)
    Exclude(u, v) => (u, v, false)
  }
}

///|
/// Certify the reference optimum with a matching and a vertex cover of
/// equal size. Check with graph.verify(proof).
pub fn Report::proof(self : Report) -> Proof {
  { matching: self.matching(), cover: self.minimum_cover(), }
}

///|
/// Optimize a single decision without running a new maximum matching.
/// Returns None for an absent candidate. The cost of a decision is
/// report.size - proof.matching.length(), either zero or one pair.
/// Check with graph.verify(proof, rule=the_same_constraint).
pub fn Report::constrain(self : Report, rule : Constraint) -> Proof? {
  let (u, v, required) = rule.parts()
  guard self.classify(u, v) is Some(status) else { return None }
  let chosen = self.m.l[u] == v
  let changes = chosen != required
  let costs_one = changes && status != Flexible
  let matching = if !changes {
    self.matching()
  } else if status == Flexible {
    self.exchange(u, v)
  } else {
    let next = self.m.l.copy()
    if required {
      // Both endpoints of a forbidden edge have distinct partners.
      next[self.m.r[v]] = -1
      next[u] = v
    } else {
      next[u] = -1
    }
    pairs(next)
  }
  // For a costly change, close the current source set under reachability
  // from the HEAD of the candidate's residual arc. The tail stays outside,
  // since a path back to it would make the edge flexible.
  let extra = if costs_one {
    Some(predecessors(self.arcs, if required { self.g.left + v } else { u }))
  } else {
    None
  }
  fn inside(x : Int32) -> Bool {
    self.from_source[x] >= 0 ||
    (match extra {
      None => false
      Some(parent) => parent[x] >= 0
    })
  }
  let left = []
  let right = []
  for i in 0..<self.g.left {
    if !(required && i == u) && !inside(i) {
      left.push(i)
    }
  }
  for j in 0..<self.g.right {
    if !(required && j == v) && inside(self.g.left + j) {
      right.push(j)
    }
  }
  Some({ matching, cover: { left, right, }, })
}
