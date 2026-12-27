///|
fn Names::select(self : Names, ids : Array[Int32]) -> Json {
  @json.to_json(ids.map(i => self.labels[i]))
}

///|
fn Request::pair(self : Request, p : (Int32, Int32)) -> Json {
  [Json::string(self.left.labels[p.0]), Json::string(self.right.labels[p.1])]
}

///|
fn Request::matching(self : Request, pairs : Array[(Int32, Int32)]) -> Json {
  Json::array(pairs.map(p => self.pair(p)))
}

///|
fn Request::cover(self : Request, c : @matchscope.Cover) -> Json {
  { "left": self.left.select(c.left), "right": self.right.select(c.right) }
}

///|
fn shortage(
  value : @matchscope.Shortage?,
  demand : Names,
  supply : Names,
) -> Json {
  guard value is Some(gap) else { return @json.null }
  {
    "demand": demand.select(gap.demand),
    "neighbors": supply.select(gap.neighbors),
    "deficit": @json.to_json(gap.deficit),
  }
}

///|
fn Names::participation(
  self : Names,
  a : @matchscope.Report,
  vertex : (Int32) -> @matchscope.Vertex,
) -> Json raise Issue {
  let result : Array[Json] = []
  for i, name in self.labels {
    let status = match a.participation(vertex(i)) {
      Some(AlwaysMatched) => "always"
      Some(SometimesMatched) => "sometimes"
      Some(NeverMatched) => "never"
      None =>
        raise Issue("verification_failed", "$", "Invalid vertex in the report")
    }
    result.push({ "name": Json::string(name), "status": Json::string(status) })
  }
  Json::array(result)
}

///|
fn Request::baseline(
  self : Request,
  a : @matchscope.Report,
  p : @matchscope.Proof,
) -> Json raise Issue {
  let edges : Array[Json] = []
  for edge in a.edges() {
    let (u, v, status) = edge
    let label = match status {
      Forced => "forced"
      Flexible => "flexible"
      Forbidden => "forbidden"
    }
    edges.push({
      "left": Json::string(self.left.labels[u]),
      "right": Json::string(self.right.labels[v]),
      "status": Json::string(label),
    })
  }
  let options = a.repair_options()
  {
    "size": @json.to_json(a.size),
    "matching": self.matching(p.matching),
    "cover": self.cover(p.cover),
    "edges": Json::array(edges),
    "participation": {
      "left": self.left.participation(a, i => Left(i)),
      "right": self.right.participation(a, i => Right(i)),
    },
    "shortages": {
      "left": shortage(a.left_shortage(), self.left, self.right),
      "right": shortage(a.right_shortage(), self.right, self.left),
    },
    "repairs": {
      "left": self.left.select(options.left),
      "right": self.right.select(options.right),
      // At most 4096² in this interface, exactly representable as a JSON number.
      "count": Json::number(options.count.to_double()),
    },
  }
}

///|
fn Request::constrained(
  self : Request,
  g : @matchscope.Graph,
  size : Int32,
) -> Json raise Issue {
  if self.rules.is_empty() {
    return @json.null
  }
  let p = match g.constrain_all(self.rules) {
    Ok(p) => p
    Err(UnknownCandidate(i, _, _)) =>
      raise Issue(
        "unknown_candidate",
        "$.rules[\{i}]",
        "Rule must refer to an existing candidate",
      )
    Err(ConflictingRules(first, i)) =>
      raise Issue(
        "conflicting_rules",
        "$.rules[\{i}]",
        "Conflicts with $.rules[\{first}]",
      )
  }
  guard g.verify_all(p, self.rules) else {
    raise Issue("verification_failed", "$.rules", "Invalid constrained proof")
  }
  {
    "size": @json.to_json(p.matching.length()),
    "loss": @json.to_json(size - p.matching.length()),
    "matching": self.matching(p.matching),
    "remaining_cover": self.cover(p.cover),
  }
}

///|
fn addition_proof(
  g : @matchscope.Graph,
  a : @matchscope.Report,
  u : Int32,
  v : Int32,
) -> @matchscope.Proof raise Issue {
  if a.classify(u, v) is Some(_) {
    raise Issue(
      "existing_edge", "$.repair", "Proposed candidate already exists",
    )
  }
  match a.repair(u, v) {
    None => {
      // A non-improving addition touches a mandatory vertex. The
      // standard cover contains mandatory left vertices. If it misses
      // both endpoints, the mirrored cover must contain the right one.
      let base = a.proof()
      if base.cover.left.contains(u) || base.cover.right.contains(v) {
        base
      } else {
        guard a.participation_proof(Right(v)) is Some(w) &&
          w.status == AlwaysMatched &&
          g.verify_participation(w, Right(v)) else {
          raise Issue(
            "verification_failed", "$.repair", "Cannot certify unchanged capacity",
          )
        }
        w.optimum
      }
    }
    Some(plan) => {
      guard g.verify_repair(plan) else {
        raise Issue("verification_failed", "$.repair", "Invalid repair witness")
      }
      // The original cover plus either new endpoint bounds the new graph.
      let cover = plan.original_cover
      cover.left.push(u)
      cover.left.sort()
      { matching: plan.matching, cover, }
    }
  }
}

///|
fn Request::proposed_repair(
  self : Request,
  g : @matchscope.Graph,
  a : @matchscope.Report,
) -> Json raise Issue {
  guard self.repair is Some((u, v)) else { return @json.null }
  let p = addition_proof(g, a, u, v)
  {
    "added": self.pair((u, v)),
    "size": @json.to_json(p.matching.length()),
    "gain": @json.to_json(p.matching.length() - a.size),
    "matching": self.matching(p.matching),
    "cover": self.cover(p.cover),
  }
}

///|
/// Rules and a proposed addition are independent comparisons to the
/// same unmodified baseline. No partial output is emitted on error.
fn audit(text : String) -> Json raise Issue {
  let req = parse_request(text)
  guard @matchscope.graph(
      req.left.labels.length(),
      req.right.labels.length(),
      req.edges,
    )
    is Ok(g) else {
    raise Issue("verification_failed", "$.edges", "Invalid resolved graph")
  }
  let a = g.analyze()
  let p = a.proof()
  guard g.verify(p) else {
    raise Issue("verification_failed", "$", "Invalid baseline proof")
  }
  let constrained = req.constrained(g, a.size)
  let repair = req.proposed_repair(g, a)
  {
    "schema": 1,
    "ok": true,
    "baseline": req.baseline(a, p),
    "constrained": constrained,
    "repair": repair,
  }
}
