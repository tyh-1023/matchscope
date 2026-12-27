# 用命名候选表诊断任务分配

`cmd/audit` 只在本地分析一份 JSON。它不修改输入文件，也不连接调度系统。每项任务和每台机器最多参与一对，所有任务的权重相同。

## 运行示例

从项目根目录执行以下命令，输入和输出都使用 UTF-8。

```sh
moon run -q --target wasm cmd/audit -- --file examples/runners.json
```

[示例输入](../examples/runners.json)中有四项任务。两项签名任务只能交给同一台机器，静态检查可以换机器，文档只能交给文档机。

| 比较 | 结果 | 关键证据 |
|---|---|---|
| 原图 | 最多 3 对 | `baseline.shortages.left` 中两项签名需求只有一个邻居，缺口为 1 |
| 同时执行三条规则 | 最多 2 对 | 签名乙占用签名机，静态检查的另外两个候选被排除，只剩文档能安排 |
| 单独允许签名甲使用构建机一 | 最多 4 对 | 签名乙继续用签名机，静态检查改用构建机二，文档继续使用文档机 |

[完整预期输出](../examples/runners.report.json)已展开便于阅读。程序实际输出一行 JSON，可以直接交给脚本处理。三组结果分别位于 `baseline`、`constrained` 和 `repair`。后两组都是对原图的独立试算。即使输入中同时有规则和新增候选，`repair` 也不会继承 `rules`。

### 接入脚本

支持文件和管道的目标为 `wasm` 和 `native`。下例适用于 Bash。

```sh
moon run -q --target wasm cmd/audit -- --stdin < examples/runners.json
```

PowerShell 可以直接指定文件，避免通过命令行转义引号。先检查进程状态，再读取业务字段。

```powershell
$result = moon run -q --target wasm cmd/audit -- --file examples/runners.json
$status = $LASTEXITCODE
$report = $result | ConvertFrom-Json
if ($status -ne 0) {
    throw "$($report.error.path) $($report.error.message)"
}
$report.baseline.size
$report.constrained.loss
$report.repair.gain
```

三个值依次为 3、1、1。四个后端都可以用 `--json` 传入一个参数，适合小型公开样例。下面的命令适用于 Bash。

```sh
moon run -q --target wasm-gc cmd/audit -- --json '{"left":["one","two"],"right":["pool"],"edges":[["one","pool"],["two","pool"]]}'
```

参数长度受操作系统限制，命令行历史也可能留存内容。业务数据优先使用文件或标准输入。运行 `moon run -q cmd/audit -- --help` 查看帮助。每次只选一个输入来源。

## 输入约定

最小输入为 `{"left":[],"right":[],"edges":[]}`。所有顶层字段都区分大小写。未识别的字段、重复 JSON 键和显式传入的 `null` 会被拒绝。

| 字段 | 是否必填 | 格式与上限 |
|---|---|---|
| `left` | 是 | 任务名称数组，最多 4,096 项 |
| `right` | 是 | 资源名称数组，最多 4,096 项 |
| `edges` | 是 | 每项为 `[左名称, 右名称]`，最多 32,768 项 |
| `rules` | 否 | 每项为 `["require", 左名称, 右名称]` 或 `["exclude", 左名称, 右名称]`，最多 8,192 项 |
| `repair` | 否 | 一个尚未存在的候选 `[左名称, 右名称]`，两端都要在相应名称数组内 |

- 名称在同一侧唯一，允许两侧重名。按字符串精确匹配，不会自动修改大小写或空白。名称占 1 至 128 个 UTF-16 编码单元，不能含控制字符或首尾空白。
- 数组顺序决定内部编号和输出顺序。重复候选与完全相同的规则会合并，上限按合并前计。规则必须引用现有候选。不同的固定配对不能占用同一端点，也不能同时固定和排除同一候选。
- 输入最多 1 MiB，文件和标准输入接受 UTF-8 字节顺序标记，计入总字节数。JSON 容器最多嵌套三层，对应对象、列表、候选或规则元组。这些上限适用于命令行工具。

## 读取结果

成功时退出码为 0，`schema` 为 1，`ok` 为 `true`。

| 字段 | 含义 |
|---|---|
| `baseline.size`、`matching` | 原图最多能同时安排多少对，以及一份达到该数量的方案 |
| `baseline.cover` | 每条候选至少接触其中一个顶点，点数恰好等于最大配对数 |
| `baseline.edges` | 去重后的候选，`forced` 表示必须选，`flexible` 表示可替换，`forbidden` 表示一旦选用就无法达到原图最大配对数 |
| `baseline.participation` | 每侧每个名称的状态。所有最大方案都配上为 `always`，有时配上为 `sometimes`，始终轮空为 `never` |
| `baseline.shortages` | 每侧分别列出 `demand`、完整对侧邻域 `neighbors` 和差额 `deficit`。该侧能全部配上时为 `null` |
| `baseline.repairs` | 左右数组任选一个组合即可多配一对。`count` 是组合总数，无可行选项时为 0 |
| `constrained` | 同时应用规则后的配对数、损失数、匹配和余图覆盖。去重后的固定配对数加上余图覆盖大小等于结果大小。没有规则时为 `null` |
| `repair` | 单独增加指定候选后的配对数、增加数、匹配和新图点覆盖。若候选无助于增容，则 `gain` 为 0 并保留原匹配。没提议新增时为 `null` |

要核对这次新增是否值得，先确认 `repair.matching` 中每对都是原候选或指定的新增候选，且没有复用任一侧的名称。再确认 `repair.cover` 覆盖原候选和新增候选，且点数等于匹配大小。这两项一起证明新的最优值。即使配对数没有增加，新图的覆盖也可能与原图不同。

### 错误处理

诊断失败时退出码为 2，只输出一份错误对象，不输出部分方案。比如在示例的三条规则后追加 `["exclude", "签名乙", "签名机"]`，会收到

```json
{
  "schema": 1,
  "ok": false,
  "error": {
    "code": "conflicting_rules",
    "path": "$.rules[3]",
    "message": "Conflicts with $.rules[0]"
  }
}
```

脚本按 `code` 和从 0 开始的 `path` 处理错误，`message` 用于人工排查。构建失败或宿主程序无法启动时不会生成诊断 JSON。

| 类别 | 错误代码 |
|---|---|
| 调用方式、文件与编码 | `usage`、`unsupported_input`、`read_failed`、`invalid_utf8` |
| JSON 结构与规模 | `input_too_large`、`too_deep`、`invalid_json`、`expected_object`、`missing_field`、`unknown_field`、`expected_array`、`too_many_items` |
| 名称与候选 | `expected_name`、`invalid_name`、`duplicate_name`、`unknown_name`、`invalid_pair` |
| 规则与新增候选 | `invalid_rule`、`invalid_action`、`unknown_candidate`、`conflicting_rules`、`existing_edge` |
| 内部证据未通过核验 | `verification_failed` |

## 复现测试

```sh
moon test cmd/audit
node tests/cli.mjs
```

[输入测试](../cmd/audit/audit_wbtest.mbt)覆盖空图、同名、引号、重复项和输入上限。对 3 × 3 图上全部 2,304 种单边新增情形，测试重新构造新图，逐份核验匹配和点覆盖。

[进程测试](../tests/cli.mjs)依次构建四个后端，核对完整中文示例、错误路径和退出码。对支持管道的两个后端，还会同时用满 1 MiB、两侧各 4,096 个名称、32,768 条候选和 8,192 条规则，并测试文件、超限输入和编码错误。只测某个后端可运行 `node tests/cli.mjs wasm-gc`。测试脚本使用 Node.js 自带模块。
