///|
/// InvalidSize carries the two counts. InvalidEdge carries (index, left, right)
/// for the first invalid pair, before any sorting or duplicate removal.
#derive(Eq, Debug)
pub(all) enum InputError {
  InvalidSize(Int32, Int32)
  InvalidEdge(Int32, Int32, Int32)
}

///|
/// A simple bipartite graph with zero-based IDs per side.
pub struct Graph {
  left : Int32
  right : Int32
  priv rows : Array[Array[Int32]]
}

///|
/// Validate and copy the input. Duplicate candidates count as one edge.
/// Non-negative counts plus two auxiliary nodes must fit in an Int32.
pub fn graph(
  left : Int32,
  right : Int32,
  edges : ArrayView[(Int32, Int32)],
) -> Result[Graph, InputError] {
  if left < 0 || right < 0 || left > 2147483645 - right {
    return Err(InvalidSize(left, right))
  }
  for i, pair in edges {
    let (u, v) = pair
    if u < 0 || u >= left || v < 0 || v >= right {
      return Err(InvalidEdge(i, u, v))
    }
  }
  let rows : Array[Array[Int32]] = Array::makei(left, _ => [])
  for pair in edges {
    let (u, v) = pair
    rows[u].push(v)
  }
  for u in 0..<left {
    let row = rows[u]
    row.sort()
    let unique = []
    for i, v in row {
      if i == 0 || row[i - 1] != v {
        unique.push(v)
      }
    }
    rows[u] = unique
  }
  Ok({ left, right, rows, })
}

///|
fn Graph::has_edge(self : Graph, u : Int32, v : Int32) -> Bool {
  u >= 0 && u < self.left && self.rows[u].binary_search(v) is Ok(_)
}
