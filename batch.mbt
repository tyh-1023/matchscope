///|
/// Rule positions are zero-based, before removing duplicate decisions.
/// UnknownCandidate(index, u, v) names a pair absent from the graph.
/// ConflictingRules(first, index) points to the earliest incompatible
/// predecessor of the first decision that cannot be applied.
#derive(Eq, Debug)
pub(all) enum RuleError {
  UnknownCandidate(Int32, Int32, Int32)
  ConflictingRules(Int32, Int32)
}

///|
/// Entries point to the first rule reserving a vertex or excluding an edge.
/// An untouched row needs no exclusion table, even in a dense graph.
priv struct Decisions {
  left : Array[Int32]
  right : Array[Int32]
  excluded : Array[Array[Int32]]
  count : Int32
}

///|
fn Decisions::blocked(self : Decisions, u : Int32, col : Int32) -> Bool {
  self.excluded[u].length() > 0 && self.excluded[u][col] >= 0
}

///|
fn Graph::decisions(
  self : Graph,
  rules : ArrayView[Constraint],
) -> Result[Decisions, RuleError] {
  let left = Array::make(self.left, -1)
  let right = Array::make(self.right, -1)
  let excluded : Array[Array[Int32]] = Array::make(self.left, [])
  let mut count = 0
  for i, rule in rules {
    let (u, v, required) = rule.parts()
    if u < 0 || u >= self.left {
      return Err(UnknownCandidate(i, u, v))
    }
    guard self.rows[u].binary_search(v) is Ok(col) else {
      return Err(UnknownCandidate(i, u, v))
    }
    let reserved = left[u] >= 0 && left[u] == right[v]
    if required {
      if reserved {
        continue
      }
      let banned = if excluded[u].is_empty() { -1 } else { excluded[u][col] }
      let mut first = i
      for prior in [left[u], right[v], banned] {
        if prior >= 0 && prior < first {
          first = prior
        }
      }
      if first < i {
        return Err(ConflictingRules(first, i))
      }
      left[u] = i
      right[v] = i
      count += 1
    } else {
      if reserved {
        return Err(ConflictingRules(left[u], i))
      }
      if excluded[u].is_empty() {
        excluded[u] = Array::make(self.rows[u].length(), -1)
      }
      if excluded[u][col] < 0 {
        excluded[u][col] = i
      }
    }
  }
  Ok({ left, right, excluded, count, })
}

///|
/// Optimize all decisions together. Repeated identical rules are harmless.
/// Each candidate must exist, even if another rule reserves its endpoint.
/// The proof keeps the original IDs, including in its remaining-graph cover.
/// Check it with graph.verify_all(proof, rules).
pub fn Graph::constrain_all(
  self : Graph,
  rules : ArrayView[Constraint],
) -> Result[Proof, RuleError] {
  let d = match self.decisions(rules) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let rows : Array[Array[Int32]] = Array::makei(self.left, _ => [])
  for u, row in self.rows {
    if d.left[u] >= 0 {
      continue
    }
    for col, v in row {
      if d.right[v] < 0 && !d.blocked(u, col) {
        rows[u].push(v)
      }
    }
  }
  // Reserved vertices are isolated, so the cover cannot contain them.
  let remaining : Graph = { ..self, rows, }
  let m = remaining.solve()
  let source = self.left + self.right
  let reachable = predecessors(remaining.residual(m).out, source)
  let cover = remaining.cover_from(reachable)
  for rule in rules {
    if rule is Require(u, v) {
      m.l[u] = v
    }
  }
  Ok({ matching: pairs(m.l), cover, })
}
