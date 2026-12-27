# MatchScope

零第三方依赖的 MoonBit 二分匹配库。面向需要解释一对一分配结果的应用。详见 [项目提案](Proposal.md)。

当前实现已支持校验输入并找出一组包含最多配对的方案。全局歧义诊断、替代证据和 Mooncakes 发布仍在进行中。

## 本地运行

先[安装 MoonBit](https://www.moonbitlang.com/download)，再执行

```sh
git clone https://github.com/tyh-1023/matchscope.git
cd matchscope
moon check --deny-warn
moon build
moon test
```

[首个测试](matching_test.mbt)模拟两项任务和两台机器。任务 1 只能用机器 0，任务 0 需要让出机器 0，才能同时运行两项任务。

```mbt
let g = @matchscope.graph(2, 2, [(0, 0), (0, 1), (1, 0)]).unwrap()
assert_eq(g.maximum(), [(0, 1), (1, 0)])
```

两侧下标均从 0 开始，重复候选会合并。示例只对已知有效的常量输入使用 `unwrap()`。应用接收外部输入时应处理 `Err`。

## 许可与开发

[MIT](LICENSE) · OpenAI Codex 参与接口设计、实现、测试与文档编写。
