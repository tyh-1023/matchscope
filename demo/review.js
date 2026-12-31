'use strict';
(() => {
const $ = id => document.getElementById(id);
const cases = [
 {tab:"CI 排队",left:["签名甲","签名乙","静态检查","文档"],right:["签名机","构建机一","构建机二","文档机"],edges:[[0,0],[1,0],[2,0],[2,1],[2,2],[3,3]],sel:[1,0],leftName:"任务",rightName:"机器",unit:"项",max:"最多并行",title:"为什么有空闲机器，任务还在排队？",desc:"两项签名任务共用一台签名机。试着给其中一项增设可用的构建机，观察排队情况。",caution:"这里只修改模拟的候选。真实调度还要先核对权限与机器能力。"},
 {tab:"档案校对",left:["原件甲","原件乙"],right:["扫描件 0","扫描件 1"],edges:[[0,0],[0,1],[1,0]],sel:[0,0],leftName:"原件",rightName:"扫描件",unit:"对",max:"最多归档",title:"把扫描件 0 给甲，乙还能归档吗？",desc:"乙暂时只有一种选择。试算把扫描件 0 指定给甲，再补录乙与扫描件 1 的候选关系。",caution:"一条漏录的候选可能改变所有必选关系。请先核实原件和扫描件。"},
 {tab:"回单核对",left:["回单甲","回单乙","回单丙"],right:["订单 A","订单 B","订单 C"],edges:[[0,0],[0,1],[1,0],[1,1],[2,2]],sel:[0,0],leftName:"回单",rightName:"订单",unit:"对",max:"最多配对",title:"三张回单都能配上，结果就唯一吗？",desc:"甲、乙的金额相同，各有两张可能的订单。切换等量方案，看看哪个配对始终不变。",caution:"必选只在当前规则下成立。确认真实交易仍需核对原始凭据。"}
];
const names={forced:"必选",flexible:"可替换",forbidden:"会少一对",repair:"可补一对",empty:"尚未列入"};
const dot=kind=>'<i aria-hidden="true" class="ico '+kind+'"></i>';
const check='<span class="chosen" aria-hidden="true"><svg width="11" height="11" viewBox="0 0 14 14" fill="none" stroke="white" stroke-linecap="round" stroke-linejoin="round" stroke-width="2"><path d="m2 7 3 3 7-7"/></svg></span>';
const key=pair=>pair.join('-');
const isPair=(p,i,j)=>p[0]===i&&p[1]===j;
const used=(m,i,j)=>m.some(p=>isPair(p,i,j));
let scene, settings, edges, report, sel, trial, history, note;
function read(){
 report=globalThis.matchscopeAnalyze(settings.left.length,settings.right.length,edges);
 if(!report.verified)throw new Error('匹配证据验证未通过。');
}
function init(id){
 scene=id;
 settings=cases[scene];
 edges=settings.edges.map(edge=>edge.slice());
 sel=settings.sel.slice();
 history=[];trial=null;note='';
 read();render();speak(settings.tab+'，当前最多配成 '+report.size+' '+settings.unit+'。');
}
function choice(i,j){
 const e=report.edges.find(x=>x.left===i&&x.right===j);
 if(e)return e;
 const fix=report.repairs.find(x=>isPair(x.added,i,j));
 return fix?{status:'repair',solution:fix.matching}:{status:'empty'};
}
function baseJSON(){
 return {left:settings.left,right:settings.right,edges:edges.map(([a,b])=>[settings.left[a],settings.right[b]])};
}
function focusId(id){
 const el=$(id);
 if(el)el.focus({preventScroll:true});
}
function speak(msg){$('status').textContent=msg}
function select(p){
 sel=p;trial=null;note='';render();focusId('cell-'+key(p));
 speak($('proofTitle').textContent+'，'+names[choice(...p).status]+'。'+$('why').textContent);
}
function change(){
 const prior=report.size;
 history.push({edges,sel});
 const removing=used(edges,...sel);
 edges=removing?edges.filter(p=>!isPair(p,...sel)):edges.concat([sel]).sort(([i,j],[k,l])=>i-k||j-l);
 read();trial=null;
 note=(removing?'已移除':'已添加')+'候选，最优数量'+(report.size===prior?'仍为 '+prior:'从 '+prior+' 变为 '+report.size)+'。';
 render();focusId('cell-'+key(sel));speak(note);
}
function simulate(){
 const [i,j]=sel;
 const e=choice(i,j);
 if(e.status==='flexible')return {m:e.alternative,label:'等量替换',action:'看另一方案'};
 if(e.status==='forced')return {m:e.excluded,label:'排除后',action:'试算排除'};
 if(e.status==='forbidden')return {m:e.required,label:'指定后',action:'试算指定'};
 if(e.status==='repair')return {m:e.solution,label:'补充后',action:'预览新增'};
 const r=globalThis.matchscopeAnalyze(settings.left.length,settings.right.length,[...edges,sel]);
 if(!r.verified)throw new Error('新增候选验证未通过。');
 const next=r.edges.find(edge=>edge.left===i&&edge.right===j);
 return {m:next.required,label:'补入并指定后',action:'补入并指定'};
}
function toggleTrial(){
 trial=trial?null:simulate();note='';
 render();focusId('trial');
 speak($('plan').innerText);
}
function render(){
 const {left:L,right:R,unit,max,leftName,rightName}=settings;
 const [i,j]=sel,e=choice(i,j),m=trial?trial.m:report.matching;
 const base=report.size,changed=history.length,missing=!used(edges,i,j);
 const matches=a=>a.map(k=>L[k]).join('、');
 const machines=a=>a.map(k=>R[k]).join('、');
 $('scenes').innerHTML=cases.map((x,n)=>'<button id="scene-'+n+'" data-scene="'+n+'" aria-pressed="'+(scene===n)+'">'+x.tab+'</button>').join('');
 $('undo').disabled=!changed;
 $('reset').disabled=!changed&&!trial&&key(sel)===key(settings.sel);
 $('headline').textContent=changed?(base===L.length?'每个'+leftName+'都能配到一个'+rightName:('仍有 '+(L.length-base)+' 个'+leftName+'无法同时配上')):settings.title;
 $('explain').textContent=changed?settings.caution:settings.desc;
 $('metric').textContent=max+' · 当前';
 $('score').innerHTML=base+' <b>/ '+L.length+'</b>';
 $('edgecount').textContent=edges.length+' 条候选 · '+report.repairs.length+' 种补法';
 const grid=$('grid');
 grid.style.setProperty('--n',R.length);
 grid.style.setProperty('--mrows',L.length);
 grid.setAttribute('role','group');
 grid.setAttribute('aria-label',leftName+'与'+rightName+'候选矩阵');
 let html='<span class="label rowlabel corner">'+leftName+' / '+rightName+'</span>';
 for(const r of R)html+='<span class="label">'+r+'</span>';
 for(let a=0;a<L.length;a++){
   html+='<span class="label rowlabel">'+L[a]+'</span>';
   for(let b=0;b<R.length;b++){
     const kind=choice(a,b).status,active=used(m,a,b);
     const desc=L[a]+' 与 '+R[b]+'，'+names[kind]+(active?'，方案中已配对':'');
     html+='<button id="cell-'+a+'-'+b+'" data-cell="'+a+'-'+b+'" class="cell '+kind+'" title="'+desc+'" aria-label="'+desc+'" aria-pressed="'+(i===a&&j===b)+'">'+dot(kind)+(active?check:'')+'</button>';
   }
 }
 grid.innerHTML=html;
 $('hint').textContent=trial?'勾选显示试算方案，类别和总数按原输入标注。':'点格子看原因。勾表示已选，空位可添加候选。';
 const sim=trial||simulate();
 const why={
   flexible:'有的最优方案包含这对，有的不含。切换方案后，仍能配成 '+base+' '+unit+'。',
   forced:'所有最优方案都包含这对。排除后，最多只能配成 '+sim.m.length+' '+unit+'。',
   forbidden:'这是允许的候选。若指定这对，最多只能配成 '+sim.m.length+' '+unit+'，比当前少 '+(base-sim.m.length)+' '+unit+'。',
   repair:'只增加这条候选，就能由 '+base+' '+unit+' 提升到 '+sim.m.length+' '+unit+'。先预览，再决定是否修改输入。',
   empty:'仅添加此候选，最优数量仍为 '+base+'。如果同时指定它，最多能配成 '+sim.m.length+' '+unit+'。'
 };
 $('analysis').innerHTML='<div class="ticket '+e.status+'">'+dot(e.status)+names[e.status]+'</div><h2 id="proofTitle">'+L[i]+' → '+R[j]+'</h2><p id="why">'+why[e.status]+'</p><div class="decision"><button id="trial" aria-pressed="'+!!trial+'" class="primary">'+(trial?'回到当前方案':sim.action)+'</button><button id="change">'+(missing?'添加候选':'移除候选')+'</button></div>';
 const outcome=m.length;
 const destination=(list,a)=>list.find(p=>p[0]===a)?.[1]??-1;
 const unmapped=scene===0?'排队中':'未配对';
 const list=L.map((label,a)=>{
  const b=destination(m,a),altered=b!==destination(report.matching,a);
  return '<div class="listrow'+(b<0?' pending':'')+(altered?' changed':'')+'"><span>'+label+'</span><span aria-hidden="true">'+(b===-1?'·':'→')+'</span><span>'+(b<0?unmapped:R[b])+'</span></div>';
 }).join('');
 let summary=trial?'临时试算，输入未变。高亮行是本次调整的配对。':'当前最优方案已通过匹配和最小点覆盖验证。';
 if(trial&&!L.some((_,a)=>destination(m,a)!==destination(report.matching,a)))summary='试算后分配不变，原始输入保持不变。';
 $('plan').innerHTML='<div class="row"><strong>'+(trial?trial.label+' · 试算':'当前最优方案')+'</strong><span class="change'+(outcome<base?' loss':'')+'">'+(trial?base+' → ':'')+outcome+' '+unit+'</span></div><div class="list">'+list+'</div><div class="footmsg">'+(note||summary)+'</div>';
 const sh=report.shortage,cov=report.cover,repairs=report.repairs;
 const flex=report.edges.find(x=>x.status==='flexible');
 const measure=['项','份','张'][scene];
 const neighborMeasure=['台','份','张'][scene];
 const text=sh?matches(sh.demand)+' 共 '+sh.demand.length+' '+measure+'，'+(sh.neighbors.length?'可选的'+rightName+'只有 '+sh.neighbors.length+' '+neighborMeasure+'（'+machines(sh.neighbors)+'）':'没有可用的'+rightName)+'，至少有 '+sh.deficit+' '+measure+(scene===0?'要排队。':'无法配上。'):(flex?'所有'+leftName+'都能配上。至少存在两种同样多的方案。':'所有'+leftName+'都能配上，当前最大匹配唯一。');
 $('facts').innerHTML='<strong>'+(sh?'瓶颈':'检查结果')+'</strong><span>'+text+'</span>'+(repairs.length?'<button id="repair" type="button">预览一种补法</button>':flex?'<button id="swap" type="button">对比等量方案</button>':'');
 const coverList=[matches(cov.left),machines(cov.right)].filter(Boolean).join('、')||'空集';
 $('detail').innerHTML='<section><h3>为什么是 '+base+' '+unit+'？</h3><p>上面的当前方案已经配成 '+base+' '+unit+'。最小点覆盖取 '+coverList+'，共 '+(cov.left.length+cov.right.length)+' 个端点。每条候选至少碰到其中一个，每个端点至多用一次，所以不可能配得更多。</p>'+(sh?'<p>Hall 缺陷为 '+sh.deficit+'，即这组'+leftName+'的数量减去其所有候选'+rightName+'的数量。</p>':'')+'<p>'+settings.caution+'</p><p>输入使用一对一、无权、单位容量。表格中的分类对所有最大匹配成立。</p></section><pre></pre>';
 $('detail').querySelector('pre').textContent=JSON.stringify(baseJSON(),null,1).replace(/\[\s*("[^"]+"),\s*("[^"]+")\s*\]/g,'[$1, $2]');
}
$('scenes').addEventListener('click',event=>{
 const btn=event.target.closest('[data-scene]');if(!btn)return;
 const value=Number(btn.dataset.scene);if(value!==scene)init(value);
 focusId('scene-'+value);
});
$('grid').addEventListener('click',event=>{
 const btn=event.target.closest('[data-cell]');if(!btn)return;
 select(btn.dataset.cell.split('-').map(Number));
});
$('grid').addEventListener('keydown',event=>{
 const p=event.target.closest('[data-cell]');if(!p)return;
 const [i,j]=p.dataset.cell.split('-').map(Number);
 const add={ArrowLeft:[0,-1],ArrowRight:[0,1],ArrowUp:[-1,0],ArrowDown:[1,0]}[event.key];
 if(!add)return;
 event.preventDefault();focusId('cell-'+key([i+add[0],j+add[1]]));
});
$('analysis').addEventListener('click',event=>{
 if(event.target.id==='trial')toggleTrial();
 if(event.target.id==='change')change();
});
$('facts').addEventListener('click',event=>{
 const first=report.repairs[0];
 if(event.target.id==='repair'&&first)sel=first.added;
 else if(event.target.id==='swap'){
   const x=report.edges.find(e=>e.status==='flexible');
   if(!x)return;sel=[x.left,x.right];
 }else return;
 trial=null;toggleTrial();
 $('analysis').scrollIntoView({block:'nearest'});
});
$('reset').addEventListener('click',()=>{init(scene);focusId('scene-'+scene);speak('已还原示例。')});
$('undo').addEventListener('click',()=>{
 if(!history.length)return;
 ({edges,sel}=history.pop());trial=null;read();note='已撤销修改，当前最大匹配为 '+report.size+'。';render();
 focusId('cell-'+key(sel));speak(note);
});
$('save').addEventListener('click',()=>{
 const url=URL.createObjectURL(new Blob([JSON.stringify(baseJSON(),null,2)+'\n'],{type:'application/json;charset=utf-8'}));
 const a=document.createElement('a');a.href=url;a.download='matchscope-'+['runners','archive','receipts'][scene]+'.json';
 document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);
});
init(0);
})();
