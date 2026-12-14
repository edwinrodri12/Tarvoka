"use strict";
const {test}=require("node:test");
const {reconcile}=require("./audit_release_tree_reconciliation.cjs");
function regression(reconcile) {
 const h=n=>n.toString(16).padStart(40,"0"), f=(path,n,mode="100644")=>({path,sha:h(n),mode,type:mode==="160000"?"commit":"blob"}),d=(path)=>({path,sha:h(999),mode:"040000",type:"tree"}),t=(...tree)=>({sha:h(100),truncated:false,tree});
 const a=f("a",1),b=f("b",2),a2=f("a",3),b2=f("b",4);let passed=0;
 function check(name,fn){if(!fn())throw Error("FAIL "+name);passed++;}
 function rejects(fn){try{fn();return false;}catch{return true;}}
 check("disjoint edits and exact proposed",()=>reconcile(t(a,b),t(a2,b),t(a,b2),t(a2,b2)).proposed_matches);
 check("same edits coalesce",()=>reconcile(t(a),t(a2),t(a2)).counts.identical_both===1);
 check("different edits conflict",()=>!reconcile(t(a),t(a2),t(f("a",5))).clean);
 check("delete vs modify",()=>reconcile(t(a),t(),t(a2)).conflicts.length===1);
 check("delete both",()=>reconcile(t(a),t(),t(),t()).proposed_matches);
 check("unilateral deletion",()=>reconcile(t(a,b),t(b),t(a,b2),t(b2)).proposed_matches);
 check("mode-only divergence",()=>!reconcile(t(a),t(f("a",1,"100755")),t(f("a",1,"120000"))).clean);
 check("omitted proposed path",()=>reconcile(t(a),t(a,b),t(a),t(a)).proposed_matches===false);
 check("extra proposed path",()=>reconcile(t(a),t(a),t(a),t(a,b)).mismatches.length===1);
 check("file-directory collision",()=>reconcile(t(),t(a),t(d("a"),f("a/x",9))).structural_conflicts.length===1);
 check("truncated refused",()=>rejects(()=>reconcile({...t(a),truncated:true},t(a),t(a))));
 check("duplicate refused",()=>rejects(()=>reconcile(t(a,a),t(a),t(a))));
 check("missing parent refused",()=>rejects(()=>reconcile(t(f("a/x",9)),t(),t())));
 check("invalid path refused",()=>rejects(()=>reconcile(t(f("../x",9)),t(),t())));
 check("invalid mode refused",()=>rejects(()=>reconcile(t(f("a",1,"100600")),t(),t())));
 check("submodule mode retained",()=>reconcile(t(),t(f("sub",7,"160000")),t(),t(f("sub",7,"160000"))).proposed_matches);
 return passed;
}
test("sixteen exact tree reconciliation and rejection cases",()=>{if(regression(reconcile)!==16)throw Error("Missing checks");});
