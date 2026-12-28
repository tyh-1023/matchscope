# MatchScope

[![CI](https://github.com/tyh-1023/matchscope/actions/workflows/ci.yml/badge.svg)](https://github.com/tyh-1023/matchscope/actions/workflows/ci.yml) · [MIT](LICENSE) · [JSON 命令行](docs/cli.md) · [中文原理与验收](docs/verification.md) · [AI 辅助设计资料](Proposal.md)

**同样能配成两对，哪一对换不得？** MatchScope 用 MoonBit 分析所有最大基数二分匹配。只求解一次，就能区分必选、可替换、会损失配对数的候选，并按需生成另一份完整方案。仅使用 MoonBit 标准库。

例如两项 GPU 任务都只能用 A 机器，普通任务可以用 A 或 B。最多同时跑两项。

| 候选 | 状态 | 原因 |
|---|---|---|
| GPU 甲 → A | `Flexible` | 可以换成 GPU 乙 |
| GPU 乙 → A | `Flexible` | 可以换成 GPU 甲 |
| 普通任务 → A | `Forbidden` | 一旦占用 A，两项 GPU 任务都无法运行 |
| 普通任务 → B | `Forced` | 每个能运行两项任务的方案都要用这一对 |

单条边的判断针对整张图。`Flexible` 之间仍可能互斥。若业务要求权重、优先级、多对一，或需要核实交易事实，请在调用方另行处理。

## 一分钟运行

先[安装 MoonBit](https://www.moonbitlang.com/download)，再执行

```sh
git clone https://github.com/tyh-1023/matchscope.git
cd matchscope
moon check --deny-warn
moon build
moon run cmd/demo
moon run -q --target wasm cmd/audit -- --file examples/runners.json
moon test
```

[示例程序](cmd/demo/main.mbt)依次演示同额回单、CI 排队、档案校对。所有名称和候选均为示例数据。

## 用自己的任务名和机器名运行

复制 [runners.json](examples/runners.json)，把 `left`、`right` 和 `edges` 换成自己的名称和候选。可选的 `rules` 用于同时固定或排除多对，`repair` 用于试算新增一项兼容关系。两种试算分别与原图比较，互不叠加。

```sh
moon run -q --target wasm cmd/audit -- --file examples/runners.json
```

示例中签名甲和签名乙争用同一台签名机。现有配置能并行运行 3 项任务，执行三条规则后只剩 2 项。若单独允许签名甲使用构建机一，就能同时运行 4 项。[完整 JSON 报告](examples/runners.report.json)还列出每条候选和每个顶点的状态、瓶颈证据及全部 4 种有效增容选择。

CLI 只读输入，在标准输出写一份 JSON。成功时退出码为 0，输入无效时退出码为 2。支持文件、标准输入和直接传入 JSON，后端差异及错误处理见[命令行指南](docs/cli.md)。

## 在自己的模块里使用

从源码运行可使用上面的命令。使用 Mooncakes 发行包时，在调用方模块执行 `moon add tyh-1023/matchscope`，然后在调用方的 `moon.pkg` 添加

```moonbit
import {
  "tyh-1023/matchscope",
} for "test"
```

下面的代码可放入调用方的 `runner_test.mbt`，再执行 `moon test`。若在非测试代码中调用，请删去导入声明末尾的 `for "test"`。

```moonbit
test "runner bottleneck" {
  let input = [(0, 0), (1, 0), (2, 0), (2, 1)]
  let graph = @matchscope.graph(3, 2, input).unwrap()
  let report = graph.analyze()
  assert_eq(report.size, 2)
  assert_eq(report.matching(), [(0, 0), (2, 1)])
  assert_true(report.classify(2, 1) is Some(Forced))
  assert_true(report.classify(2, 0) is Some(Forbidden))
  assert_eq(report.alternative(1, 0), Some([(1, 0), (2, 1)]))
  assert_true(report.participation(Right(0)) is Some(AlwaysMatched))
  let turn = report.participation_proof(Left(0)).unwrap()
  assert_true(turn.status is SometimesMatched)
  assert_eq(turn.alternative, Some([(1, 0), (2, 1)]))
  assert_true(graph.verify_participation(turn, Left(0)))
  let gap = report.left_shortage().unwrap()
  assert_eq(gap.demand, [0, 1])
  assert_eq(gap.neighbors, [0])
  assert_eq(gap.deficit, 1)
  assert_true(graph.verify(report.proof()))
  let cost = report.constrain(Require(2, 0)).unwrap()
  assert_eq(cost.matching, [(2, 0)])
  assert_true(graph.verify(cost, rule=Require(2, 0)))
  let rules : Array[@matchscope.Constraint] = [Require(1, 0), Exclude(2, 1)]
  let batch = graph.constrain_all(rules).unwrap()
  assert_eq(batch.matching, [(1, 0)])
  assert_true(graph.verify_all(batch, rules))
}

test "enable one more runner" {
  let g = @matchscope.graph(3, 3, [(0, 0), (1, 0), (2, 1), (2, 2)]).unwrap()
  let a = g.analyze()
  assert_eq(a.size, 2)
  let options = a.repair_options()
  assert_eq(options.left, [0, 1])
  assert_eq(options.right, [1, 2])
  assert_eq(options.count, 4L)
  let plan = a.repair(0, 1).unwrap()
  assert_eq(plan.matching, [(0, 1), (1, 0), (2, 2)])
  assert_true(g.verify_repair(plan))
}
```

两侧编号分别从 0 开始。重复候选会合并，输入顺序不影响输出。上例只对已知合法的常量使用 `unwrap()`。外部输入应先匹配 `Ok(graph)` 或 `Err(error)`。错误 `InvalidEdge(index, u, v)` 保留原始数组中首条非法候选的位置。`InvalidSize(left, right)` 表示数量为负或连同辅助节点超出 Int32 范围。大图会按声明的顶点数分配内存，应用应根据可用内存限制外部输入规模。

## 接口

| 调用 | 结果 |
|---|---|
| `graph.maximum()` | 仅需要一份最大匹配时使用 |
| `graph.analyze()` | 生成含最大匹配、歧义索引和缺口证据的报告 |
| `report.size`、`report.matching()` | 最大配对数及参考方案 |
| `report.edges()` | 按左右编号排序的去重三元组 `(u, v, status)` |
| `report.classify(u, v)` | 候选状态。越界或输入中不存在该边时为 `None` |
| `report.alternative(u, v)` | 仅对可替换边返回与参考方案相比该边选中状态相反的等量匹配 |
| `report.participation(Left(u))` | 顶点在全部最优方案中的参与状态。查询右侧时传 `Right(v)`，越界时返回 `None` |
| `report.participation_proof(vertex)` | 返回顶点参与状态及可核验的证据。可以轮空时另附一份参与情况相反的方案 |
| `graph.verify_participation(proof, vertex)` | 用原候选、点覆盖和匹配核验顶点状态 |
| `report.repair_options()` | 所有能多配一对的单条新增候选，表示为两组端点及 `Int64` 组合数 |
| `report.can_repair(u, v)` | 单独新增该候选能否多配一对。候选已存在、越界或无收益时都返回 `false` |
| `report.repair(u, v)` | 能多配一对时返回新增候选、增广后的匹配和原图点覆盖，否则返回 `None` |
| `graph.verify_repair(plan)` | 按原图核验修复方案，确认只需增加这条候选即可多配一对 |
| `report.minimum_cover()` | 覆盖每条候选边的一组顶点，数量等于最大配对数 |
| `report.left_shortage()`、`report.right_shortage()` | 指定侧有缺口时返回需求集合、对侧完整邻域和确切缺口，否则为 `None` |
| `report.proof()` | 参考匹配和等大的点覆盖，可传给 `graph.verify(proof)` |
| `report.constrain(Require(u, v))` | 必须选中此候选时的一份最优匹配与余图点覆盖。候选不存在时返回 `None` |
| `report.constrain(Exclude(u, v))` | 必须排除此候选时的一份最优匹配与余图点覆盖。候选不存在时返回 `None` |
| `graph.verify(proof, rule=Require(u, v))` | 独立核对可行性与上界。排除候选时相应传入 `Exclude(u, v)` |
| `graph.constrain_all(rules)` | 同时固定或排除多条候选，返回 `Ok(proof)` 或带原始规则位置的 `Err(error)` |
| `graph.verify_all(proof, rules)` | 不调用求解器，按整组规则核对匹配和余图点覆盖 |

每个数组结果都是独立副本。修改返回值不会改变报告。详细签名见 [pkg.generated.mbti](pkg.generated.mbti)。

### 谁一定能配上

两项 GPU 任务都能在某份最大匹配中运行，也都可能轮空，状态为 `SometimesMatched`。GPU 机器在每份最大匹配中都会被使用，状态为 `AlwaysMatched`，即使它没有固定的任务。若另有一台机器没有任何任务可运行，它的状态就是 `NeverMatched`。这里的结论逐个顶点成立，两项 GPU 任务无法同时运行。

顶点证据中的 `optimum` 给出参考方案和一份点覆盖。对于恒匹配的顶点，覆盖中一定包含它。只有可以轮空时 `alternative` 才含有另一份匹配。这两份匹配中恰有一份使用了目标顶点。

### 只改一项兼容配置，怎样多跑一个任务

第二段测试中，任务 0 和 1 争用机器 0，任务 2 可以用机器 1 或 2。要多跑一个任务，可以从 `options.left` 任选一项任务，再从 `options.right` 任选一台机器，增加这项兼容关系。两组编号的笛卡尔积就是全部有效选择，四种方案中只需落实一种。

即使目标任务和机器在原方案中都已配上，也可以让其他任务改用空出来的机器。上例给出了一份可行的改配方案。调用不会修改原图，能否实际开放某项兼容关系仍需由业务方判断。若任一侧已全部配上，则两个端点数组都为空，`count` 为零。

### 如果必须打破原方案

例子中的普通任务若一定要用 GPU 机器，最多只能配成一对。`constrain(Require(2, 0))` 会给出这一对及其最优性证据。固定这一对后，去掉已占用的任务和机器，剩下的图没有任何候选边，因此空点覆盖就证明不能再多配一对。`verify` 只用原始候选和给定规则核对证据，不运行最大匹配算法。

一条规则可用 `report.constrain` 直接查询。多条规则的损失不能简单相加。假设两项任务都能在任意一台机器上运行。单独取消第一项任务的任一候选仍可配成两对，同时取消这两条候选就只能配成一对。`graph.constrain_all([Exclude(0, 0), Exclude(0, 1)])` 会重新求解余图，给出实际最优值和证据。

规则位置从 0 开始。完全相同的规则只生效一次。`UnknownCandidate(i, u, v)` 表示第 i 条规则涉及原图中不存在的候选。`ConflictingRules(j, i)` 表示第 i 条规则首次产生冲突，j 是与它冲突的最早一条。不同的固定配对不能共享端点，同一对也不能既固定又排除。空规则数组等价于无约束求解。

## 验证与许可

[独立穷举测试](exhaustive_test.mbt)覆盖两侧各 0 至 4 个顶点的全部 74,963 张图，逐项核对 588,752 个顶点、578,305 条候选、578,305 个缺边位置和 1,156,610 个单边条件。另有 [20,000 步深链测试](robustness_test.mbt)和 [可复现基准](analysis_bench_test.mbt)。算法、复杂度、如何手工复核以及局限见 [原理与验收](docs/verification.md)。

采用 [MIT](LICENSE) 许可。OpenAI Codex 深度参与了接口设计、代码、测试和文档编写。[Proposal.md](Proposal.md) 保留为 AI 辅助设计资料。数学参考与算法说明见[原理与验收](docs/verification.md)。
