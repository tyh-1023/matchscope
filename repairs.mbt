///|
/// Every pair in left × right is a missing candidate whose addition
/// raises capacity by one. Both arrays are empty if no such pair exists.
/// The product can exceed Int32 even when both arrays are small.
#derive(Eq, Debug)
pub struct RepairOptions {
  left : Array[Int32]
  right : Array[Int32]
  count : Int64
}

///|
/// A matching AFTER one new candidate is enabled and a minimum cover
/// BEFORE that change. Removing 'added' yields an original optimum.
#derive(Eq, Debug)
pub(all) struct Repair {
  added : (Int32, Int32)
  matching : Array[(Int32, Int32)]
  original_cover : Cover
}

///|
/// Return all capacity-increasing additions in O(V) time and space.
/// The graph itself is unchanged.
pub fn Report::repair_options(self : Report) -> RepairOptions {
  let g = self.g
  if self.size == g.left || self.size == g.right {
    return { left: [], right: [], count: 0L, }
  }
  let left = select_ids(self.from_source, 0, g.left, true)
  let right = select_ids(self.to_sink, g.left, g.right, true)
  let count = left.length().to_int64() * right.length().to_int64()
  { left, right, count, }
}

///|
/// Constant-time lookup. Invalid IDs, existing candidates and additions
/// that cannot improve the maximum all return false.
pub fn Report::can_repair(self : Report, u : Int32, v : Int32) -> Bool {
  u >= 0 &&
  u < self.g.left &&
  v >= 0 &&
  v < self.g.right &&
  self.from_source[u] >= 0 &&
  self.to_sink[self.g.left + v] >= 0
}

///|
/// Build an augmented matching using the proposed addition, if it helps.
/// Follow the two precomputed search trees without searching or solving.
pub fn Report::repair(self : Report, u : Int32, v : Int32) -> Repair? {
  guard self.can_repair(u, v) else { return None }
  let offset = self.g.left
  let source = offset + self.g.right
  let sink = source + 1
  let next = self.m.l.copy()
  next[u] = v
  // Prefix S -> u. Walk backward and record each left-to-right step.
  let mut end = u
  while end != source {
    let start = self.from_source[end]
    if start < offset {
      next[start] = end - offset
    }
    end = start
  }
  // Suffix v -> T. The two trees cannot intersect: S cannot reach T.
  let mut start = offset + v
  while start != sink {
    let end = self.to_sink[start]
    if start < offset {
      next[start] = end - offset
    }
    start = end
  }
  Some({
    added: (u, v),
    matching: pairs(next),
    original_cover: self.minimum_cover(),
  })
}

///|
/// Independently check the increase against the original graph.
/// Dropping the new edge must leave a matching as large as the old cover.
pub fn Graph::verify_repair(self : Graph, repair : Repair) -> Bool {
  let (u, v) = repair.added
  if u < 0 ||
    u >= self.left ||
    v < 0 ||
    v >= self.right ||
    self.has_edge(u, v) ||
    repair.matching.length() > self.left ||
    repair.matching.length() > self.right {
    return false
  }
  let previous = []
  let mut found = false
  for pair in repair.matching {
    if pair == repair.added && !found {
      found = true
    } else if pair.0 == u || pair.1 == v {
      return false
    } else {
      previous.push(pair)
    }
  }
  found && self.verify({ matching: previous, cover: repair.original_cover, })
}
