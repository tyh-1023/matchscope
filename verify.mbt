///|
fn membership(ids : Array[Int32], n : Int32) -> Array[Bool]? {
  let seen = Array::make(n, false)
  for i in ids {
    if i < 0 || i >= n || seen[i] {
      return None
    }
    seen[i] = true
  }
  Some(seen)
}

///|
/// Verify a matching and an upper bound without trusting the solver.
/// Supply the same rule used for constrain(). With no rule, verifies the
/// unconstrained problem. Rejects duplicate vertices and out-of-range IDs.
/// Complexity is O(V + E) time and O(V) temporary space.
pub fn Graph::verify(self : Graph, proof : Proof, rule? : Constraint) -> Bool {
  let (u, v, required) = match rule {
    None => (-1, -1, false)
    Some(decision) => {
      let (u, v, required) = decision.parts()
      if !self.has_edge(u, v) {
        return false
      }
      (u, v, required)
    }
  }
  let used_l = Array::make(self.left, false)
  let used_r = Array::make(self.right, false)
  let mut chosen = false
  for pair in proof.matching {
    let (a, b) = pair
    // Each valid left ID occurs at most once. The sum of all inspected
    // row lengths is at most E, even using direct containment checks.
    if a < 0 ||
      a >= self.left ||
      b < 0 ||
      b >= self.right ||
      used_l[a] ||
      used_r[b] ||
      !self.rows[a].contains(b) {
      return false
    }
    used_l[a] = true
    used_r[b] = true
    if a == u && b == v {
      chosen = true
    }
  }
  if chosen != required {
    return false
  }
  let cover = proof.cover
  guard membership(cover.left, self.left) is Some(left) else { return false }
  guard membership(cover.right, self.right) is Some(right) else { return false }
  if required && (left[u] || right[v]) {
    return false
  }
  let bound = cover.left.length() +
    cover.right.length() +
    (if required { 1 } else { 0 })
  if proof.matching.length() != bound {
    return false
  }
  for a in 0..<self.left {
    if left[a] || (required && a == u) {
      continue
    }
    for b in self.rows[a] {
      if right[b] || (required && b == v) || (a == u && b == v) {
        continue
      }
      return false
    }
  }
  true
}
