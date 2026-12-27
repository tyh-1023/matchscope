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
  match rule {
    None => self.verify_all(proof, [])
    Some(decision) => self.verify_all(proof, [decision])
  }
}

///|
/// Verify simultaneous decisions directly against the original candidates.
/// Invalid rules fail verification. This does not solve a matching problem.
pub fn Graph::verify_all(
  self : Graph,
  proof : Proof,
  rules : ArrayView[Constraint],
) -> Bool {
  guard self.decisions(rules) is Ok(d) else { return false }
  let partner = Array::make(self.left, -1)
  let used_r = Array::make(self.right, false)
  for pair in proof.matching {
    let (a, b) = pair
    // Each valid left ID occurs at most once. The sum of all inspected
    // row lengths is at most E, even using direct containment checks.
    if a < 0 ||
      a >= self.left ||
      b < 0 ||
      b >= self.right ||
      partner[a] >= 0 ||
      used_r[b] ||
      !self.rows[a].contains(b) {
      return false
    }
    partner[a] = b
    used_r[b] = true
  }
  for rule in rules {
    let (u, v, required) = rule.parts()
    if (partner[u] == v) != required {
      return false
    }
  }
  let cover = proof.cover
  guard membership(cover.left, self.left) is Some(left) else { return false }
  guard membership(cover.right, self.right) is Some(right) else { return false }
  for u in cover.left {
    if d.left[u] >= 0 {
      return false
    }
  }
  for v in cover.right {
    if d.right[v] >= 0 {
      return false
    }
  }
  let bound = cover.left.length() + cover.right.length() + d.count
  if proof.matching.length() != bound {
    return false
  }
  for a in 0..<self.left {
    if left[a] || d.left[a] >= 0 {
      continue
    }
    for col, b in self.rows[a] {
      if right[b] || d.right[b] >= 0 || d.blocked(a, col) {
        continue
      }
      return false
    }
  }
  true
}
