# MatchScope 离线审阅脚本

[离线页面](../MatchScope.html)内的第一个脚本由 [MatchScope 的固定提交](https://github.com/tyh-1023/matchscope/tree/804301cd000e12af7c41790851017266ed11e434) 和本目录的 [MoonBit 接口](main.mbt.in) 编译而成。脚本只增加 `globalThis.matchscopeAnalyze`。可把完整内容直接放在网页的普通 `<script>` 中，无需联网、安装依赖或登录。

## 试算

```js
const r = globalThis.matchscopeAnalyze(4, 4, [
  [0, 0], [1, 0], [2, 0], [2, 1], [2, 2], [3, 3]
]);
console.log(r.size, r.shortage, r.repairs.length, r.verified);
```

两侧各有 4 个对象，最多只能配成 3 对。左侧 0 和 1 都只能使用右侧 0。给其中任一个增加通往右侧 1 或 2 的候选，能把容量提高到 4，合计四种单边修复。增加候选能否在实际业务中实现，仍需由使用者判断。

前两个参数是左右两侧的数量，各为 0 至 6 的整数。第三项是从 0 起的整数对数组，重复候选由原库统一去重。格式错误抛出 `TypeError`，越界或非整数抛出 `RangeError`。这个规模限制只用于交互演示。

| 返回字段 | 含义 |
| --- | --- |
| `size`、`matching`、`cover` | 最大匹配数、一组匹配以及同样大小的最小点覆盖 |
| `edges` | 每条已有候选的 `left`、`right` 和类别 `status`。必选是 `forced`，可替换是 `flexible`，任何最优解都不会选的是 `forbidden` |
| `edges[i].alternative` | 翻转本候选的选用状态、同时保持最优的完整匹配。无法翻转时为 `null` |
| `edges[i].required`、`edges[i].excluded` | 单独要求选用、单独排除此候选后的最优匹配。两次试算从同一原图出发 |
| `shortage` | 左侧供给不足的证据，含需求集合 `demand`、全部相邻的右侧对象 `neighbors` 和缺口 `deficit`。左侧能全部匹配时为 `null` |
| `repairs` | 所有能使容量加一的单边补充方案。每项含新增候选 `added` 及增加后的完整 `matching` |
| `verified` | 原库校验了原图匹配与覆盖、逐条强制与排除的证明、所有替代匹配和修复方案。校验失败会抛错，成功才返回 `true`。该字段不判断业务规则是否正确 |

建图、分析、证据生成及验证均由 MoonBit 完成。JavaScript 只检查传参格式，调用接口并解析返回值。销毁旧报告或更改展示数据不会修改原图。

## 本机重建与核对

在完整分支目录中，安装 Python 3.12、Node.js 20 和 MoonBit 工具链后，可从仓库根目录执行以下命令。使用已安装 SDK 的标准库，确保 SDK 下有 `lib/core/LICENSE` 和 `lib/core/NOTICE`。若 `moon` 由包装脚本启动，请将 `MOON_TOOLCHAIN_ROOT` 指向实际的 SDK 根目录。

~~~sh
python demo/engine/build.py
node demo/assemble.mjs
node --test demo/engine/test.mjs
node demo/check-all.mjs
~~~

[构建脚本](build.py)从本仓库根目录复制库源码到临时目录，在此注入 [main.mbt.in](main.mbt.in) 和 [moon.pkg.in](moon.pkg.in)，以 `moon build --target js --release` 构建。使用模板扩展名可以防止只在 JavaScript 下使用的演示入口进入其他后端的编译。输出脚本为本地中间文件 `demo/engine/matchscope.js`。HTML 中内嵌了库与标准库许可。

此版本使用 Moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9。编译后的引擎是 144,599 字节，SHA-256 为 `15feb636904035f82fad2800c54993d4ca979e63c123514492a3bf72f7cab4d6`。组装脚本要求该摘要相符，以发现工具链或源码差异。仅复验已发布 HTML 时，无需编译器，也无需生成此中间文件。
