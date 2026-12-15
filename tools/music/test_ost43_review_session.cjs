// Test the actual pure browser review functions extracted from the HTML generator.
const assert=require('node:assert/strict'), fs=require('node:fs'), path=require('node:path'), vm=require('node:vm');
const src=fs.readFileSync(path.join(__dirname,'build_ost43_review.py'),'utf8');
const m=src.match(/\/\/ REVIEW_CORE_BEGIN\n([\s\S]*?)\/\/ REVIEW_CORE_END/);
assert.ok(m);const ctx=vm.createContext({Map,JSON,Error,Array,Object,String});vm.runInContext(m[1],ctx);
const {parseReviews,mergeReviews}=ctx;
const track={id:'a',sha256:'a'.repeat(64)}, catalog=new Map([['a',track],['b',{id:'b',sha256:'b'.repeat(64)}]]);
const row={...track,verdict:'aprobado',notes:'prueba'}, report=rows=>JSON.stringify({schema:1,scope:'manual listening',reviews:rows});
assert.equal(parseReviews(report([row]),catalog).get('a').notes,'prueba');
assert.throws(()=>parseReviews(report([{...row,sha256:'0'.repeat(64)}]),catalog),/inválidos/);
assert.throws(()=>parseReviews(report([row,row]),catalog),/inválidos/);
assert.throws(()=>parseReviews(report([{...row,id:'x'}]),catalog),/inválidos/);
assert.throws(()=>parseReviews(report([{...row,notes:'x'.repeat(4001)}]),catalog),/inválidos/);
assert.throws(()=>parseReviews(report([{...row,verdict:'release'}]),catalog),/inválidos/);
assert.throws(()=>parseReviews(report([{...row,approval:true}]),catalog),/inválidos/);
assert.throws(()=>parseReviews(JSON.stringify({schema:1,scope:'release',reviews:[]}),catalog),/inválido/);
const current=new Map([['a',row]]), incoming=parseReviews(report([{id:'b',sha256:'b'.repeat(64),verdict:'revisar',notes:''}]),catalog);
assert.equal(mergeReviews(current,incoming).size,2);assert.equal(current.size,1);
assert.equal(mergeReviews(current,parseReviews(report([row]),catalog)).size,1);
assert.throws(()=>mergeReviews(current,parseReviews(report([{...row,notes:'diferente'}]),catalog)),/Conflicto/);assert.equal(current.get('a').notes,'prueba');
// A complete valid session can exceed the old 512 KiB cap after JSON escaping.
const fullCatalog=new Map(Array.from({length:43},(_,i)=>{const id='track_with_long_identifier_'+i;return [id,{id,sha256:'a'.repeat(64)}];}));
const fullRows=[...fullCatalog.values()].map(t=>({...t,verdict:'revisar',notes:String.fromCharCode(1).repeat(4000)}));
const fullReport=JSON.stringify({schema:1,scope:'manual listening',reviews:fullRows},null,2)+'\n';
assert.ok(Buffer.byteLength(fullReport)>512*1024);
const cap=src.match(/file\.size>(\d+)\*1024\*1024/);
assert.ok(cap);assert.ok(Buffer.byteLength(fullReport)<=Number(cap[1])*1024*1024);
assert.equal(parseReviews(fullReport,fullCatalog).size,43);
console.log('PASS OST43 review session: identity validation, atomic merge, duplicate/conflict rejection');
