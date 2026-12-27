///|
fn names(ids : Array[Int32], labels : Array[String]) -> String {
  ids.map(i => labels[i]).join("、")
}

///|
fn plan(
  pairs : Array[(Int32, Int32)],
  left : Array[String],
  right : Array[String],
) -> String {
  pairs
  .map(pair => {
    let (u, v) = pair
    "\{left[u]} → \{right[v]}"
  })
  .join("，")
}

///|
fn run_case(
  title : String,
  left : Array[String],
  right : Array[String],
  input : Array[(Int32, Int32)],
) -> Unit {
  println("【\{title}】")
  let graph = @matchscope.graph(left.length(), right.length(), input).unwrap()
  let a = graph.analyze()
  println(
    "最多 \{a.size} 对。参考方案  \{plan(a.matching(),left,right)}",
  )
  let mut shown = false
  for triple in a.edges() {
    let (u, v, status) = triple
    let label = match status {
      Forced => "必选"
      Flexible => "可替换"
      Forbidden => "选用将减少配对数"
    }
    println("  \{left[u]} → \{right[v]}  \{label}")
    if !shown && status == Flexible {
      let other = a.alternative(u, v).unwrap()
      println("  换一种配法  \{plan(other,left,right)}")
      shown = true
    }
    if status == Forbidden {
      let p = a.constrain(Require(u, v)).unwrap()
      let ok = graph.verify(p, rule=Require(u, v))
      println(
        "  若坚持此配对，最多 \{p.matching.length()} 对。证据核验通过  \{ok}",
      )
    }
  }
  if a.left_shortage() is Some(w) {
    println(
      "\{names(w.demand,left)} 只能使用 \{names(w.neighbors,right)}，至少缺 \{w.deficit} 个位置。",
    )
  }
  println("")
}

///|
fn main {
  run_case(
    "同额回单",
    ["回单甲", "回单乙", "回单丙"],
    ["订单 A", "订单 B", "订单 C"],
    [(0, 0), (0, 1), (1, 0), (1, 1), (2, 2)],
  )
  run_case(
    "CI 排队",
    ["GPU 任务甲", "GPU 任务乙", "普通任务"],
    ["GPU 机器", "普通机器"],
    [(0, 0), (1, 0), (2, 0), (2, 1)],
  )
  run_case(
    "档案校对",
    ["原件甲", "原件乙"],
    ["扫描件 0", "扫描件 1"],
    [(0, 0), (0, 1), (1, 0)],
  )
}
