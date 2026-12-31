// MIT. Exercise the actual self-contained artifact in a script-only realm.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const read = name => readFileSync(new URL(name, import.meta.url), 'utf8');
const page = read('../MatchScope.html');
const scripts = [...page.matchAll(/<script>([\s\S]*?)<\/script>/g)];
assert.equal(scripts.length, 2);
const source = scripts[0][1];
assert.match(page,/connect-src 'none'/);
assert.doesNotMatch(page,/<(?:script|img|iframe|link)\b[^>]*\b(?:src|href)=/i);
const sandbox = vm.createContext({}, {codeGeneration: {strings: false, wasm: false}});
vm.runInContext(source, sandbox, {timeout: 10000});
const analyze = (...args) => structuredClone(sandbox.matchscopeAnalyze(...args));

test('loads as a single inline script without a module loader or DOM', () => {
  assert.deepEqual(Reflect.ownKeys(sandbox), ['matchscopeAnalyze']);
  assert.doesNotMatch(source, /<\/script|<!--|^\s*(?:import|export)\s|sourceMappingURL=|\b[A-Z]:[\\/]/im);
  assert.match(source, /Permission is hereby granted, free of charge/);
  assert.match(source, /Apache License\s+Version 2.0/);
  assert.deepEqual(analyze(0,0,[]), {
    size: 0, matching: [], edges: [], cover: {left: [], right: []},
    shortage: null, repairs: [], verified: true
  });
});

test('the signed-job fixture agrees with the CLI report saved in MatchScope', () => {
  const input = JSON.parse(read('../../examples/runners.json'));
  const {baseline: b, repair} = JSON.parse(read('../../examples/runners.report.json'));
  const {left, right, edges} = input;
  const toIds = ([a,z]) => [left.indexOf(a), right.indexOf(z)];
  const names = ([a,z]) => [left[a], right[z]];
  const r = analyze(left.length, right.length, edges.map(toIds));
  assert.equal(r.verified,true);
  assert.equal(r.size,b.size);
  assert.deepEqual(r.matching.map(names),b.matching);
  assert.deepEqual(r.edges.map(e => ({left:left[e.left],right:right[e.right],status:e.status})), b.edges);
  assert.deepEqual(r.cover.left.map(i=>left[i]),b.cover.left);
  assert.deepEqual(r.cover.right.map(j=>right[j]),b.cover.right);
  assert.deepEqual(r.shortage.demand.map(i=>left[i]),b.shortages.left.demand);
  assert.deepEqual(r.shortage.neighbors.map(j=>right[j]),b.shortages.left.neighbors);
  assert.equal(r.shortage.deficit,b.shortages.left.deficit);
  assert.equal(r.repairs.length,b.repairs.count);
  const plan=r.repairs.find(p => names(p.added).every((x,j)=>x===repair.added[j]));
  assert.deepEqual(plan.matching.map(names),repair.matching);
  assert.equal(r.edges.find(e=>e.status==='forbidden').required.length,2);
  assert.equal(r.edges.find(e=>e.status==='forced').excluded.length,2);
});

test('left shortage is directional on empty, rectangular graphs', () => {
  assert.equal(analyze(0,6,[]).shortage,null);
  assert.deepEqual(analyze(6,0,[]).shortage,{demand:[0,1,2,3,4,5],neighbors:[],deficit:6});
  const empty = analyze(6,6,[]);
  assert.equal(empty.repairs.length,36);
  for(const plan of empty.repairs) assert.deepEqual(plan.matching,[plan.added]);
  const r = analyze(3,2,[[1,0],[2,1]]);
  assert.equal(r.size,2);
  assert.deepEqual(r.shortage,{demand:[0],neighbors:[],deficit:1});
  assert.deepEqual(r.repairs,[]);
});

test('all complete 6-by-6 candidates have both optima and a flipped witness', () => {
  const pairs=Array.from({length:36},(_,i)=>[Math.trunc(i/6),i%6]);
  const r=analyze(6,6,pairs);
  assert.equal(r.size,6);
  assert.equal(r.edges.length,36);
  assert.equal(r.shortage,null);
  assert.deepEqual(r.repairs,[]);
  for(const e of r.edges) {
    const includes = m => m.some(([a,b])=>a===e.left && b===e.right);
    assert.equal(e.status,'flexible');
    for(const m of [e.alternative,e.required,e.excluded]) assert.equal(m.length,6);
    assert.equal(includes(e.required),true);
    assert.equal(includes(e.excluded),false);
    assert.notEqual(includes(e.alternative),includes(r.matching));
  }
});

test('input order and duplicate entries are immaterial; calls are independent', () => {
  const original=Object.freeze([[1,1],[0,1],[0,1],[0,0]].map(Object.freeze));
  const r=analyze(2,2,original);
  const expected=analyze(2,2,[[0,0],[0,1],[1,1]]);
  assert.deepEqual(r,expected);
  r.edges.length=0;
  r.matching[0][0]=-1;
  assert.deepEqual(analyze(2,2,original),expected);
});

test('rejects invalid dimensions, non-integers, ragged pairs and sparse input', () => {
  for(const value of [-1,7,1.5,null,NaN,Infinity,'3',undefined]) {
    assert.throws(()=>analyze(value,0,[]),{name:'RangeError'});
    assert.throws(()=>analyze(0,value,[]),{name:'RangeError'});
  }
  for(const edges of [null,{},new Array(1),[{}],[[0]],[[0,1,2]],['01']]) {
    assert.throws(()=>analyze(2,2,edges),{name:'TypeError'});
  }
  for(const edges of [[[0,3]],[[2,0]],[[1,-1]],[['1',0]],[[0,NaN]],[new Array(2)]]) {
    assert.throws(()=>analyze(2,2,edges),{name:'RangeError'});
  }
});
