// Exhaust each graph the three examples can reach through cell edits.
// This independent oracle enumerates all partial one-to-one injections.
// It uses neither alternating paths nor the MatchScope verifier.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInThisContext} from 'node:vm';
const page=readFileSync(new URL('MatchScope.html',import.meta.url),'utf8');
const engine=page.match(/<script>([\s\S]*?)<\/script>/)[1];
runInThisContext(engine,{filename:'inline-matchscope.js'});
const result={graphs:0,edges:0,alternatives:0,repairs:0,shortages:0,empty:0};
for(const n of [2,3,4]){
  const e=n*n,G=1<<e,list=[];
  const bit=(i,j)=>1<<(i*n+j);
  function visit(i,cols,mask,count){
    if(i===n){list.push({mask,count});return}
    visit(i+1,cols,mask,count);
    for(let j=0;j<n;j++)if(!(cols&(1<<j)))visit(i+1,cols|(1<<j),mask|bit(i,j),count+1);
  }
  visit(0,0,0,0);
  const max=new Uint8Array(G);
  const valid=new Set(list.map(x=>x.mask));
  const pairs=Array.from({length:e},(_,k)=>[Math.floor(k/n),k%n]);
  const checkIndex=x=>Number.isInteger(x)&&x>=0&&x<n;
  const checkSet=xs=>{assert(xs.every(checkIndex));assert.equal(new Set(xs).size,xs.length)};
  function checkMatch(arr,allowed,size){
    assert.equal(arr.length,size);
    let mask=0;
    for(const [i,j] of arr){
      assert(checkIndex(i)&&checkIndex(j));
      assert(!(mask&bit(i,j)));
      mask|=bit(i,j);
    }
    assert.equal(mask&~allowed,0);assert(valid.has(mask));
    return mask;
  }
  for(let g=0;g<G;g++){
    for(const x of list)if((x.mask&~g)===0&&x.count>max[g])max[g]=x.count;
  }
  for(let g=0;g<G;g++){
    const input=pairs.filter((_,k)=>g&(1<<k));
    const r=globalThis.matchscopeAnalyze(n,n,input);
    assert(r.verified);assert.equal(r.size,max[g]);
    const m=checkMatch(r.matching,g,max[g]);
    checkSet(r.cover.left);checkSet(r.cover.right);
    assert.equal(r.cover.left.length+r.cover.right.length,max[g]);
    for(const [i,j] of input)assert(r.cover.left.includes(i)||r.cover.right.includes(j));
    if(max[g]<n){
       assert(r.shortage);const s=r.shortage;checkSet(s.demand);checkSet(s.neighbors);
       const actualNeighbors=new Set(input.filter(([i])=>s.demand.includes(i)).map(([,j])=>j));
       assert.deepEqual(new Set(s.neighbors),actualNeighbors);
       assert.equal(s.demand.length-s.neighbors.length,n-max[g]);
       assert.equal(s.deficit,n-max[g]);result.shortages++;
    }else assert.equal(r.shortage,null);
    let union=0,intersection=g;
    for(const x of list)if(x.count===max[g]&&!(x.mask&~g)){
       union|=x.mask;intersection&=x.mask;
    }
    const seen=new Set();
    for(const x of r.edges){
       const i=x.left,j=x.right,b=bit(i,j);
       assert(checkIndex(i)&&checkIndex(j)&&(g&b)&&!seen.has(b));seen.add(b);
       const expected=(intersection&b)?'forced':(union&b)?'flexible':'forbidden';
       assert.equal(x.status,expected);
       if(expected==='flexible'){
         const alt=checkMatch(x.alternative,g,max[g]);
         assert((alt^m)&b);result.alternatives++;
       }else assert.equal(x.alternative,null);
       assert(!(checkMatch(x.excluded,g^b,max[g^b])&b));
       let residual=0;
       for(const [l,u] of input)if(l!==i&&u!==j)residual|=bit(l,u);
       assert(checkMatch(x.required,g,1+max[residual])&b);result.edges++;
    }
    assert.equal(seen.size,input.length);
    const wanted=pairs.filter(([i,j])=>max[g|bit(i,j)]>max[g]);
    const fixes=new Set(wanted.map(([i,j])=>bit(i,j)));
    for(const x of r.repairs){
       const [i,j]=x.added,b=bit(i,j);
       assert(checkIndex(i)&&checkIndex(j)&&fixes.delete(b));
       assert(checkMatch(x.matching,g|b,max[g]+1)&b);result.repairs++;
    }
    assert.equal(fixes.size,0);
    if(!g)result.empty++;
    result.graphs++;
  }
  console.log('checked',n+'x'+n,G,'graphs',list.length,'partial matchings in the complete graph');
}
console.log(JSON.stringify(result));
