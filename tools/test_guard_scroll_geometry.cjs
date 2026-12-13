// Replay the actual failed mobile protection geometry (844x390) and
// exercise the same scrollbar math across changing control-panel heights.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const src=fs.readFileSync('tools/check_guard_lower_face_webgl.cjs','utf8');
const a=src.indexOf('function scrollbarDrag('),b=src.indexOf('async function dragScrollbar(',a);
assert.ok(a>=0&&b>a);
const fn=vm.runInNewContext(src.slice(a,b)+'\nscrollbarDrag',{assert,inside:r=>r.length===4&&r.every(Number.isFinite),center:(r,b)=>({x:b.x+b.width*(r[0]+r[2])/2})});
const box={x:0,y:0,width:844,height:390},bar={max:1944,min:0,page:390,rect:[.990521311759949,0,1,1],value:651.252405668428};
const button=[.637440741062164,.987179458141327,.990521311759949,1.10000002384186];
function move(bar,button,box){
  const d=(button[1]+button[3]-1)/2,dir=Math.sign(d);
  const p=fn(bar,box,dir,Math.abs(d)*bar.page);
  const track=box.height*(bar.rect[3]-bar.rect[1]),range=bar.max-bar.min;
  const travel=range-bar.page,thumb=track*bar.page/range;
  const shift=(p.end-p.start)*travel/(track-thumb);
  return {shift,center:(button[1]+button[3])/2-shift/bar.page};
}
let out=move(bar,button,box);
assert.ok(out.shift>0&&out.shift<300&&Math.abs(out.center-.5)<.01,'actual captured overshoot resolved');
out=move({...bar,value:1095.48486787986},[0,-.1512820571661,1,-.03846153989434],box);
assert.ok(out.shift<0&&Math.abs(out.center-.5)<.01,'reverse captured overshoot resolved');
let count=0;
for(const page of [320,390,600,720])for(const max of [1800,2400,3200,4800])for(const value of [0,100,500,900]){
  const track={...bar,page,max,value}; if(value>max-page)continue;
  for(const offset of [-1.8,-.58,.58,1.8]){
    const before=.5+offset;
    const target=value+offset*page;
    if(target<0||target>max-page)continue;
    const res=move(track,[0,before-.055,1,before+.055],{...box,height:page});
    assert.ok(Math.abs(res.center-.5)<Math.abs(before-.5),'must approach target, not oscillate');
    assert.ok(Math.sign(res.shift)===Math.sign(offset));
    count++;
  }
}
console.log('PASS adaptive native scrollbar geometry',count,'synthetic cases plus two captured failures');
