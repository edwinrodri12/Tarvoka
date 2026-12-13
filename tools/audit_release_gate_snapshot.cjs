#!/usr/bin/env node
"use strict";

// Read-only validator for an explicitly captured GitHub Actions gate snapshot.
// It never queries GitHub, grants merge permission, or certifies runtime itself.
const SHA=/^[a-f0-9]{40}$/;
const active=new Set(["queued","in_progress","requested","waiting","pending"]);
const exactSha=s=>typeof s==="string"&&SHA.test(s);
const positiveInteger=n=>Number.isSafeInteger(n)&&n>0;
const nonempty=s=>typeof s==="string"&&s.trim()===s&&s.length>0;
const object=v=>v!==null&&typeof v==="object"&&!Array.isArray(v);
function verify(snapshot) {
    if(!object(snapshot)||!exactSha(snapshot.expected_head)||!exactSha(snapshot.observed_branch_head))
        throw Error("Expected exact expected_head and observed_branch_head");
    const {expected_head:head,observed_branch_head:observed,expected,runs}=snapshot;
    if(!Array.isArray(expected)||expected.length===0||!Array.isArray(runs))
        throw Error("Expected nonempty gate policy and captured runs");
    const requirements=new Map(),captured=new Map(),jobEvidence=snapshot.jobs_by_run??{};
    if(!object(jobEvidence))throw Error("Malformed job evidence");
    for(const row of expected){
        if(!object(row)||!positiveInteger(row.id)||!nonempty(row.name)||!nonempty(row.event))
            throw Error("Malformed required workflow");
        if(requirements.has(row.id))throw Error("Duplicate required workflow run");
        const jobs=row.required_jobs??[];
        if(!Array.isArray(jobs)||jobs.some(j=>!nonempty(j))||new Set(jobs).size!==jobs.length)
            throw Error("Malformed required jobs");
        requirements.set(row.id,{...row,required_jobs:jobs});
    }
    for(const row of runs){
        if(!object(row)||!positiveInteger(row.id))throw Error("Malformed captured workflow");
        if(captured.has(row.id))throw Error("Duplicate captured workflow run");
        captured.set(row.id,row);
    }
    const details=[];
    for(const [id,policy] of requirements){
        const run=captured.get(id);
        const result={id,name:policy.name,status:"blocked",reason:"missing_run",required_jobs:policy.required_jobs};
        if(run){
            result.observed_head=run.head_sha??null;
            result.run_status=run.status??null;
            result.conclusion=run.conclusion??null;
            result.attempt=run.run_attempt??null;
            if(run.head_sha!==head)result.reason="wrong_head";
            else if(run.name!==policy.name||run.event!==policy.event)result.reason="wrong_workflow_identity";
            else if(!positiveInteger(run.run_attempt))result.reason="missing_attempt";
            else if(active.has(run.status)&&run.conclusion==null){result.status="pending";result.reason="not_completed";}
            else if(run.status!=="completed")result.reason="invalid_status";
            else if(run.conclusion!=="success"){result.status="failed";result.reason="non_success_conclusion";}
            else if(policy.required_jobs.length>0){
                const record=jobEvidence[String(id)];
                if(!object(record)||record.run_attempt!==run.run_attempt||!Array.isArray(record.jobs))
                    result.reason="missing_or_stale_job_evidence";
                else{
                    const byName=new Map();
                    let invalid=false;
                    for(const j of record.jobs){
                        if(!object(j)||!nonempty(j.name)||j.run_id!==id||j.run_attempt!==run.run_attempt||byName.has(j.name)){invalid=true;break;}
                        byName.set(j.name,j);
                    }
                    const bad=policy.required_jobs.filter(n=>{
                        const j=byName.get(n);
                        return !j||j.status!=="completed"||j.conclusion!=="success";
                    });
                    if(invalid)result.reason="invalid_job_identity";
                    else if(bad.length){result.reason="required_jobs_not_successful";result.failed_or_missing_jobs=bad;}
                    else{result.status="pass";result.reason="exact_workflow_and_jobs_success";}
                }
            }else{result.status="pass";result.reason="exact_workflow_success";}
        }
        details.push(result);
    }
    const counts={pass:0,pending:0,failed:0,blocked:0};
    for(const row of details)counts[row.status]++;
    const branchMatches=head===observed;
    return {
        scope:"captured_ci_gate_identity_only_not_merge_or_runtime_approval",
        expected_head:head,observed_branch_head:observed,branch_matches:branchMatches,
        all_required_ci_success:branchMatches&&counts.pass===details.length,
        counts,details,
        ignored_unrequested_run_ids:[...captured.keys()].filter(id=>!requirements.has(id)),
        limits:["Only explicitly required run IDs are evaluated; the caller owns completeness of the policy.",
            "Captured API data are not a cryptographic attestation or proof of logs/artifacts.",
            "Re-read the branch, PR and latest run attempt immediately before any merge.",
            "This tool does not validate gameplay, APKs, device tests or artistic approval."]
    };
}
module.exports={verify};
if(require.main===module){
    const fs=require("node:fs");
    const args=process.argv.slice(2);
    if(args.length!==1){console.error("Usage: node tools/audit_release_gate_snapshot.cjs snapshot.json");process.exitCode=2;}
    else try{
        const result=verify(JSON.parse(fs.readFileSync(args[0],"utf8")));
        console.log(JSON.stringify(result,null,2));
        if(!result.all_required_ci_success)process.exitCode=1;
    }catch(error){console.error(error.message);process.exitCode=2;}
}
