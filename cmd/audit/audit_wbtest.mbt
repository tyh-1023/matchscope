///|
fn expect_issue(text : String, code : String, path : String) -> Unit raise {
  let result = Ok(audit(text)) catch { e => Err(e) }
  guard result is Err(Issue(actual, location, message)) else {
    fail("expected a structured error")
  }
  assert_eq(actual, code)
  assert_eq(location, path)
  assert_false(message.is_empty())
}

///|
test "empty input arrays have a complete, unambiguous JSON result" {
  let input =
    #|{"left":[],"right":[],"edges":[],"rules":[]}
  @json.json_inspect(audit(input), content={
    "schema": 1,
    "ok": true,
    "baseline": {
      "size": 0,
      "matching": [],
      "cover": { "left": [], "right": [] },
      "edges": [],
      "participation": { "left": [], "right": [] },
      "shortages": { "left": null, "right": null },
      "repairs": { "left": [], "right": [], "count": 0 },
    },
    "constrained": null,
    "repair": null,
  })
}

///|
test "names are local to a side, and an unhelpful proposal has gain zero" {
  let input =
    #|{"left":["A"],"right":["A","B"],"edges":[["A","A"]],"repair":["A","B"]}
  let req = parse_request(input)
  let g = @matchscope.graph(1, 2, req.edges).unwrap()
  @json.json_inspect(req.proposed_repair(g, g.analyze()), content={
    "added": ["A", "B"],
    "size": 1,
    "gain": 0,
    "matching": [["A", "A"]],
    "cover": { "left": ["A"], "right": [] },
  })
}

///|
test "a zero-gain proposal may require a different optimal cover" {
  let input =
    #|{"left":["A","B","C"],"right":["X","Y"],"edges":[["A","X"],["B","X"],["C","Y"]],"repair":["A","Y"]}
  let req = parse_request(input)
  let g = @matchscope.graph(3, 2, req.edges).unwrap()
  let a = g.analyze()
  assert_eq(a.minimum_cover().left, [2])
  assert_eq(a.minimum_cover().right, [0])
  @json.json_inspect(req.proposed_repair(g, a), content={
    "added": ["A", "Y"],
    "size": 2,
    "gain": 0,
    "matching": [["A", "X"], ["C", "Y"]],
    "cover": { "left": [], "right": ["X", "Y"] },
  })
}

///|
test "the proof covers the enlarged graph for all 2304 additions on three by three" {
  let mut checked = 0
  for mask in 0..<512 {
    let edges = []
    for i in 0..<9 {
      if (mask & (1 << i)) != 0 {
        edges.push((i / 3, i % 3))
      }
    }
    let g = @matchscope.graph(3, 3, edges).unwrap()
    let a = g.analyze()
    for i in 0..<9 {
      if (mask & (1 << i)) != 0 {
        continue
      }
      let p = addition_proof(g, a, i / 3, i % 3)
      edges.push((i / 3, i % 3))
      let changed = @matchscope.graph(3, 3, edges).unwrap()
      assert_true(changed.verify(p))
      ignore(edges.pop())
      checked += 1
    }
  }
  assert_eq(checked, 2304)
}

///|
test "candidate order and duplicates do not change a named report" {
  let raw =
    #|{"left":["编译 🚀","__proto__"],"right":["\"pool\""],"edges":[["__proto__","\"pool\""],["编译 🚀","\"pool\""],["__proto__","\"pool\""]],"rules":[["require","__proto__","\"pool\""],["require","__proto__","\"pool\""]]}
  let canonical =
    #|{"left":["编译 🚀","__proto__"],"right":["\"pool\""],"edges":[["编译 🚀","\"pool\""],["__proto__","\"pool\""]],"rules":[["require","__proto__","\"pool\""]]}
  let document = audit(raw).stringify()
  assert_eq(document, audit(canonical).stringify())
  assert_true(document.contains("编译 🚀"))
  assert_true(document.contains("__proto__"))
  assert_true(@json.parse(document) == audit(raw))
}

///|
test "strict JSON and field validation reject typos and duplicate decoded keys" {
  expect_issue("{", "invalid_json", "$")
  expect_issue("[] []", "invalid_json", "$")
  expect_issue("{\"left\":[],\"\\u006ceft\":[]}", "invalid_json", "$")
  expect_issue("[".repeat(200) + "]".repeat(200), "too_deep", "$")
  let quoted =
    #|{"left":["a\"[[[[[","a\\\"{{{{{"],"right":[],"edges":[]}
  assert_eq(parse_request(quoted).left.labels.length(), 2)
  expect_issue("[]", "expected_object", "$")
  expect_issue("{\"edge\":[]}", "unknown_field", "$[\"edge\"]")
  expect_issue("{}", "missing_field", "$.left")
  expect_issue("{\"left\":[]}", "missing_field", "$.right")
  expect_issue("{\"left\":[],\"right\":[]}", "missing_field", "$.edges")
  expect_issue("{\"left\":false}", "expected_array", "$.left")
}

///|
test "invalid and duplicate names fail before building a graph" {
  expect_issue("{\"left\":[0]}", "expected_name", "$.left[0]")
  expect_issue("{\"left\":[\"A\",\"A\"]}", "duplicate_name", "$.left[1]")
  expect_issue(
    "{\"left\":[],\"right\":[\"A\",\"A\"]}", "duplicate_name", "$.right[1]",
  )
  for
    name in [
      "",
      " ",
      " A",
      "A ",
      "A\nB",
      "A\tB",
      "x".repeat(129),
      "🚀".repeat(65),
    ] {
    let request : Json = { "left": [Json::string(name)] }
    expect_issue(request.stringify(), "invalid_name", "$.left[0]")
  }
}

///|
test "tuple and rule failures identify the original input position" {
  let prefix = "{\"left\":[\"A\"],\"right\":[\"B\",\"C\"],\"edges\":"
  expect_issue(prefix + "[[\"A\"]]}", "invalid_pair", "$.edges[0]")
  expect_issue(prefix + "[[\"A\",0]]}", "expected_name", "$.edges[0][1]")
  expect_issue(prefix + "[[\"X\",\"C\"]]}", "unknown_name", "$.edges[0][0]")
  expect_issue(
    prefix + "[[\"A\",\"B\"],[\"A\",\"X\"]]}",
    "unknown_name",
    "$.edges[1][1]",
  )
  let edges = prefix + "[[\"A\",\"B\"]],"
  expect_issue(edges + "\"repair\":null}", "invalid_pair", "$.repair")
  expect_issue(edges + "\"repair\":[\"A\",\"B\"]}", "existing_edge", "$.repair")
  expect_issue(edges + "\"rules\":null}", "expected_array", "$.rules")
  let rules = edges + "\"rules\":["
  expect_issue(rules + "[\"exclude\",\"A\"]]}", "invalid_rule", "$.rules[0]")
  expect_issue(
    rules + "[\"other\",\"A\",\"B\"]]}",
    "invalid_action",
    "$.rules[0][0]",
  )
  expect_issue(
    rules + "[\"require\",\"A\",\"C\"]]}",
    "unknown_candidate",
    "$.rules[0]",
  )
  let conflict = rules + "[\"exclude\",\"A\",\"B\"],[\"require\",\"A\",\"B\"]]}"
  expect_issue(conflict, "conflicting_rules", "$.rules[1]")
}

///|
test "limits count input bytes and array entries before deduplication" {
  expect_issue(" ".repeat(MAX_BYTES + 1), "input_too_large", "$")
  expect_issue("界".repeat(MAX_BYTES / 3 + 1), "input_too_large", "$")
  let labels : Json = { "left": @json.to_json(Array::make(4097, "x")) }
  expect_issue(labels.stringify(), "too_many_items", "$.left")
  let edges : Json = {
    "left": [],
    "right": [],
    "edges": @json.to_json(Array::make(32769, 0)),
  }
  expect_issue(edges.stringify(), "too_many_items", "$.edges")
  let rules : Json = {
    "left": [],
    "right": [],
    "edges": [],
    "rules": @json.to_json(Array::make(8193, 0)),
  }
  expect_issue(rules.stringify(), "too_many_items", "$.rules")
}
