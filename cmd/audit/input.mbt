///|
const MAX_BYTES = 1048576

///|
priv suberror Issue {
  Issue(String, String, String)
}

///|
fn Issue::response(self : Issue) -> Json {
  let Issue(code, path, message) = self
  {
    "schema": 1,
    "ok": false,
    "error": {
      "code": Json::string(code),
      "path": Json::string(path),
      "message": Json::string(message),
    },
  }
}

///|
priv struct Names {
  labels : Array[String]
  ids : Map[String, Int32]
}

///|
priv struct Request {
  left : Names
  right : Names
  edges : Array[(Int32, Int32)]
  rules : Array[@matchscope.Constraint]
  repair : (Int32, Int32)?
}

///|
fn records(
  fields : Map[String, Json],
  key : String,
  limit : Int32,
) -> Array[Json] raise Issue {
  let path = "$.\{key}"
  match fields.get(key) {
    None => raise Issue("missing_field", path, "Required array is missing")
    Some(Array(rows)) => {
      if rows.length() > limit {
        raise Issue(
          "too_many_items",
          path,
          "At most \{limit} entries are allowed",
        )
      }
      rows
    }
    _ => raise Issue("expected_array", path, "Expected an array")
  }
}

///|
fn parse_names(fields : Map[String, Json], key : String) -> Names raise Issue {
  let ids : Map[String, Int32] = Map([])
  let labels = []
  for i, item in records(fields, key, 4096) {
    let path = "$.\{key}[\{i}]"
    guard item is String(name) else {
      raise Issue("expected_name", path, "Expected a string")
    }
    if name.is_empty() ||
      name.length() > 128 ||
      name.trim_by(c => c.is_whitespace()).length() != name.length() ||
      name.iter().any(c => c.is_control()) {
      raise Issue(
        "invalid_name", path, "Use 1-128 UTF-16 units without control characters or surrounding whitespace",
      )
    }
    if ids.get(name) is Some(index) {
      raise Issue(
        "duplicate_name",
        path,
        "Name already used at $.\{key}[\{index}]",
      )
    }
    ids[name] = i
    labels.push(name)
  }
  { labels, ids, }
}

///|
fn Names::resolve(
  self : Names,
  value : Json,
  path : String,
) -> Int32 raise Issue {
  guard value is String(name) else {
    raise Issue("expected_name", path, "Expected a name string")
  }
  guard self.ids.get(name) is Some(id) else {
    raise Issue(
      "unknown_name", path, "Name is absent from the corresponding side",
    )
  }
  id
}

///|
fn parse_pair(
  item : Json,
  path : String,
  left : Names,
  right : Names,
) -> (Int32, Int32) raise Issue {
  guard item is Array([a, b]) else {
    raise Issue("invalid_pair", path, "Expected [left_name, right_name]")
  }
  (left.resolve(a, "\{path}[0]"), right.resolve(b, "\{path}[1]"))
}

///|
/// A valid request needs at most object -> list -> tuple. Reject excessive
/// nesting before the JSON decoder allocates its tree. Leave syntax errors
/// to the decoder and ignore brackets inside quoted names.
fn check_depth(text : String) -> Unit raise Issue {
  let mut depth = 0
  let mut quoted = false
  let mut escaped = false
  for c in text {
    if quoted {
      if escaped {
        escaped = false
      } else if c == '\\' {
        escaped = true
      } else if c == '"' {
        quoted = false
      }
    } else if c == '"' {
      quoted = true
    } else if c == '[' || c == '{' {
      depth += 1
      if depth > 3 {
        raise Issue(
          "too_deep", "$", "Requests may nest at most three containers",
        )
      }
    } else if c == ']' || c == '}' {
      depth -= 1
    }
  }
}

///|
fn parse_request(text : String) -> Request raise Issue {
  if text.length() > MAX_BYTES || @utf8.encode(text).length() > MAX_BYTES {
    raise Issue("input_too_large", "$", "Input exceeds 1 MiB")
  }
  check_depth(text)
  let root = @json.parse(text, reject_duplicate_keys=true) catch {
    error => {
      let detail = error.to_string()
      let message = if detail.length() <= 256 {
        detail
      } else {
        "Invalid JSON document"
      }
      raise Issue("invalid_json", "$", message)
    }
  }
  guard root is Object(fields) else {
    raise Issue("expected_object", "$", "Expected a JSON object")
  }
  for key in fields.keys() {
    if key != "left" &&
      key != "right" &&
      key != "edges" &&
      key != "rules" &&
      key != "repair" {
      let path = if key.length() <= 128 {
        "$[\{@json.to_json(key).stringify()}]"
      } else {
        "$"
      }
      raise Issue(
        "unknown_field", path, "Allowed fields are left, right, edges, rules and repair",
      )
    }
  }
  let left = parse_names(fields, "left")
  let right = parse_names(fields, "right")
  let edges = records(fields, "edges", 32768).mapi((i, edge) => {
    parse_pair(edge, "$.edges[\{i}]", left, right)
  })
  let rules : Array[@matchscope.Constraint] = []
  if fields.contains("rules") {
    for i, rule in records(fields, "rules", 8192) {
      let path = "$.rules[\{i}]"
      guard rule is Array([String(action), a, b]) else {
        raise Issue(
          "invalid_rule", path, "Expected [action, left_name, right_name]",
        )
      }
      let u = left.resolve(a, "\{path}[1]")
      let v = right.resolve(b, "\{path}[2]")
      match action {
        "require" => rules.push(Require(u, v))
        "exclude" => rules.push(Exclude(u, v))
        _ =>
          raise Issue("invalid_action", "\{path}[0]", "Use require or exclude")
      }
    }
  }
  let repair = match fields.get("repair") {
    None => None
    Some(pair) => Some(parse_pair(pair, "$.repair", left, right))
  }
  { left, right, edges, rules, repair, }
}
