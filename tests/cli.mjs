// Exercise the real executable, including argument handling and process status.
// No npm install. Run from the module root with Node.js and MoonBit on PATH.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";

const source = readFileSync("examples/runners.json", "utf8");
const input = JSON.parse(source);
const expected = JSON.parse(readFileSync("examples/runners.report.json", "utf8"));
const moon = process.platform === "win32" ? "moon.exe" : "moon";
const targets = process.argv.slice(2);
if (!targets.length) targets.push("wasm-gc", "wasm", "js", "native");

function invoke(args, data) {
  const child = spawnSync(moon, args, {
    input: data,
    encoding: "utf8",
    timeout: 120_000,
    maxBuffer: 8 * 1024 * 1024,
    windowsHide: true,
  });
  if (child.error) throw child.error;
  assert.equal(child.signal, null, child.stderr);
  return child;
}

// Reach all four limits in one valid stream. The document is ASCII, so
// leading spaces pad its byte count to exactly 1 MiB.
function checkLimits(run) {
  const n = 4096;
  const left = Array.from({ length: n }, (_, i) => "L" + i);
  const right = Array.from({ length: n }, (_, i) => "R" + i);
  const edges = left.flatMap((name, i) =>
    Array.from({ length: 8 }, (_, j) => [name, right[(i + j) % n]]),
  );
  const rules = edges.filter((_, i) => i % 8 < 2).map((e) => ["exclude", ...e]);
  const repair = [left[0], right[9]];
  const text = JSON.stringify({ left, right, edges, rules, repair }).padStart(1024 * 1024);
  assert.equal(Buffer.byteLength(text), 1024 * 1024);
  const result = invoke([...run, "--stdin"], text);
  assert.equal(result.status, 0, result.stderr);
  const report = JSON.parse(result.stdout);
  assert.equal(report.baseline.edges.length, 32768);
  assert.equal(report.baseline.size, n);
  assert.equal(report.constrained.size, n);
  assert.equal(report.repair.gain, 0);
  assert.equal(report.repair.cover.left.length, n);
}

for (const target of targets) {
  // Keep compiler and linker diagnostics out of the JSON stream.
  const build = invoke(["build", "-q", "--target", target, "cmd/audit"]);
  assert.equal(build.status, 0, build.stderr);
  const run = ["run", "-q", "--target", target, "cmd/audit", "--"];
  let checks = 0;
  function request(args, data, errorCode) {
    const { status, stdout, stderr } = invoke([...run, ...args], data);
    assert.equal(status, errorCode ? 2 : 0, stderr + stdout);
    // No status banners, partial reports, or second JSON document.
    assert.equal(stdout.trim().split("\n").length, 1, stdout);
    const result = JSON.parse(stdout);
    if (errorCode) {
      assert.equal(result.ok, false);
      assert.equal(result.schema, 1);
      assert.equal(result.error.code, errorCode);
      assert.ok(result.error.message.length);
      assert.ok(result.error.path.startsWith("$"));
      assert.equal("baseline" in result, false);
    } else {
      assert.deepEqual(result, expected);
    }
    checks++;
    return result;
  }

  const help = invoke([...run, "--help"]);
  assert.equal(help.status, 0, help.stderr);
  assert.match(help.stdout, /--json/);
  request(["--json", source]);
  request(["--json", "{bad"], undefined, "invalid_json");
  request(["--json", source, "--stdin"], undefined, "usage");
  const conflict = {
    ...input,
    rules: [...input.rules, ["exclude", "签名乙", "签名机"]],
  };
  const failure = request(["--json", JSON.stringify(conflict)], undefined, "conflicting_rules");
  assert.equal(failure.error.path, "$.rules[3]");
  assert.match(failure.error.message, /rules\[0\]/);

  if (target === "native" || target === "wasm") {
    request(["--file", "examples/runners.json"]);
    request(["--file", "examples/does-not-exist.json"], undefined, "read_failed");
    request(["--stdin"], "\uFEFF" + source);
    request(["--stdin"], Buffer.from([0xc3, 0x28]), "invalid_utf8");
    request(["--stdin"], Buffer.alloc(1024 * 1024 + 1, 32), "input_too_large");
    checkLimits(run);
    checks++;
  } else {
    request(["--stdin"], undefined, "unsupported_input");
  }
  console.log(`${target} verified help and ${checks} JSON responses`);
}
