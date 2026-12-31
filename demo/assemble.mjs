import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {Script} from 'node:vm';
const here=file=>new URL(file,import.meta.url);
const read=file=>readFileSync(here(file),'utf8');
let html=read('review.html');
const engine=read('engine/matchscope.js');
assert.equal(createHash('sha256').update(engine).digest('hex'),'15feb636904035f82fad2800c54993d4ca979e63c123514492a3bf72f7cab4d6');
for (const [name,src] of Object.entries({STYLE:read('review.css'),ENGINE:engine,REVIEW:read('review.js')})){
 const marker='/* '+name+' */';
 assert.equal(html.split(marker).length,2);
 assert.doesNotMatch(src,/<\/(?:script|style)/i);
 if(name!=='STYLE')new Script(src);
 html=html.replace(marker,()=>src);
}
assert.doesNotMatch(html,/<(?:script|img|iframe|link)\b[^>]*\b(?:src|href)=/i);
writeFileSync(here('MatchScope.html'),html);
console.log('MatchScope.html',Buffer.byteLength(html),'bytes',createHash('sha256').update(html).digest('hex'));
