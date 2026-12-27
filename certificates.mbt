///|
/// Vertex IDs on the two sides. Every candidate touches the cover.
#derive(Eq, Debug)
pub(all) struct Cover {
  left : Array[Int32]
  right : Array[Int32]
}

///|
/// A set on the queried side and its exact neighborhood on the opposite side.
/// deficit = demand.length() - neighbors.length() > 0.
#derive(Eq, Debug)
pub struct Shortage {
  demand : Array[Int32]
  neighbors : Array[Int32]
  deficit : Int32
}

///|
fn select_ids(
  parent : Array[Int32],
  offset : Int32,
  count : Int32,
  reachable : Bool,
) -> Array[Int32] {
  let result = []
  for i in 0..<count {
    if (parent[offset + i] >= 0) == reachable {
      result.push(i)
    }
  }
  result
}

///|
/// A minimum vertex cover. Its cardinality equals the reported matching size.
pub fn Report::minimum_cover(self : Report) -> Cover {
  self.g.cover_from(self.from_source)
}

///|
fn Graph::cover_from(self : Graph, reachable : Array[Int32]) -> Cover {
  {
    left: select_ids(reachable, 0, self.left, false),
    right: select_ids(reachable, self.left, self.right, true),
  }
}

///|
/// Witness the exact number of left vertices no matching can accommodate.
/// Returns None if all left vertices can be matched simultaneously.
pub fn Report::left_shortage(self : Report) -> Shortage? {
  let g = self.g
  if self.size == g.left {
    return None
  }
  Some({
    demand: select_ids(self.from_source, 0, g.left, true),
    neighbors: select_ids(self.from_source, g.left, g.right, true),
    deficit: g.left - self.size,
  })
}

///|
/// Mirror of left_shortage(). Demand IDs refer to right vertices here.
pub fn Report::right_shortage(self : Report) -> Shortage? {
  let g = self.g
  if self.size == g.right {
    return None
  }
  Some({
    demand: select_ids(self.to_sink, g.left, g.right, true),
    neighbors: select_ids(self.to_sink, 0, g.left, true),
    deficit: g.right - self.size,
  })
}
