///|
/// IDs are zero-based within their own side of the graph.
#derive(Eq, Debug)
pub(all) enum Vertex {
  Left(Int32)
  Right(Int32)
}

///|
/// Whether a vertex has a partner across all maximum matchings.
#derive(Eq, Debug)
pub(all) enum Participation {
  AlwaysMatched
  SometimesMatched
  NeverMatched
}

///|
/// AlwaysMatched includes the vertex in the optimum cover.
/// SometimesMatched supplies a second optimum with opposite participation.
/// NeverMatched is witnessed by isolation in the original graph.
#derive(Eq, Debug)
pub(all) struct ParticipationProof {
  status : Participation
  optimum : Proof
  alternative : Array[(Int32, Int32)]?
}

///|
fn Graph::valid_vertex(self : Graph, vertex : Vertex) -> Bool {
  match vertex {
    Left(u) => u >= 0 && u < self.left
    Right(v) => v >= 0 && v < self.right
  }
}

///|
/// Vertex participation is the flow on its arc to the source or sink.
/// Return this arc in its current residual direction.
fn Report::vertex_arc(
  self : Report,
  vertex : Vertex,
) -> (Participation, Int32, Int32)? {
  guard self.g.valid_vertex(vertex) else { return None }
  let source = self.g.left + self.g.right
  let (a, b, matched) = match vertex {
    Left(u) => (source, u, self.m.l[u] >= 0)
    Right(v) => (self.g.left + v, source + 1, self.m.r[v] >= 0)
  }
  let status : Participation = if self.component[a] == self.component[b] {
    SometimesMatched
  } else if matched {
    AlwaysMatched
  } else {
    NeverMatched
  }
  if matched {
    Some((status, b, a))
  } else {
    Some((status, a, b))
  }
}

///|
/// Query a vertex in constant time. Invalid IDs return None.
pub fn Report::participation(self : Report, vertex : Vertex) -> Participation? {
  guard self.vertex_arc(vertex) is Some((status, _, _)) else { return None }
  Some(status)
}

///|
/// Produce a checkable witness for a vertex on either side.
/// Does not solve another matching. Invalid IDs return None.
pub fn Report::participation_proof(
  self : Report,
  vertex : Vertex,
) -> ParticipationProof? {
  guard self.vertex_arc(vertex) is Some((status, tail, head)) else {
    return None
  }
  let g = self.g
  let cover = if status == AlwaysMatched && vertex is Right(_) {
    // The mirrored cover contains every mandatory right vertex.
    Cover::{
      left: select_ids(self.to_sink, 0, g.left, true),
      right: select_ids(self.to_sink, g.left, g.right, false),
    }
  } else {
    self.minimum_cover()
  }
  let alternative = if status == SometimesMatched {
    Some(self.flip_cycle(tail, head))
  } else {
    None
  }
  Some({ status, optimum: { matching: self.matching(), cover, }, alternative, })
}

///|
fn Vertex::matched(self : Vertex, pairs : Array[(Int32, Int32)]) -> Bool {
  match self {
    Left(u) => pairs.any(pair => pair.0 == u)
    Right(v) => pairs.any(pair => pair.1 == v)
  }
}

///|
/// Verify the participation claim without computing residual reachability.
/// Every maximum matching saturates every vertex of a minimum cover.
/// A non-isolated free vertex could take any neighbor from its partner.
pub fn Graph::verify_participation(
  self : Graph,
  proof : ParticipationProof,
  vertex : Vertex,
) -> Bool {
  guard self.valid_vertex(vertex) && self.verify(proof.optimum) else {
    return false
  }
  let cover = proof.optimum.cover
  match (proof.status, proof.alternative) {
    (AlwaysMatched, None) =>
      match vertex {
        Left(u) => cover.left.contains(u)
        Right(v) => cover.right.contains(v)
      }
    (NeverMatched, None) =>
      match vertex {
        Left(u) => self.rows[u].is_empty()
        Right(v) => !self.rows.any(row => row.contains(v))
      }
    (SometimesMatched, Some(other)) =>
      self.verify({ matching: other, cover, }) &&
      vertex.matched(proof.optimum.matching) != vertex.matched(other)
    _ => false
  }
}
