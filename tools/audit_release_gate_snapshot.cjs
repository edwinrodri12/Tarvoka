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
// Optional strict PR context binds a captured run to its event base, repo,
// workflow ID and latest observed attempt. This is metadata validation only;
// run/job head_sha is not proof of the actual checkout or built artifact.
function integrationContext(snapshot,head) {
    if(!Object.hasOwn(snapshot,"integration"))return null;
    const c=snapshot.integration;
    if(!object(c)||!positiveInteger(c.repository_id)||!positiveInteger(c.pr_number)||
        !nonempty(c.head_ref)||!nonempty(c.base_ref)||c.head_ref===c.base_ref||
        !exactSha(c.expected_base)||!exactSha(c.observed_base)||
        !exactSha(c.observed_pr_head)||!exactSha(c.observed_pr_base))
        throw Error("Malformed strict integration context");
    return {...c,base_matches:c.expected_base===c.observed_base,
        pr_matches:c.observed_pr_head===head&&c.observed_pr_base===c.expected_base};
}
function eventMatches(run,context,head) {
    if(run.repository?.id!==context.repository_id||run.head_repository?.id!==context.repository_id||run.head_branch!==context.head_ref)
        return "wrong_repository_or_branch";
    if(run.event==="push")return null;
    if(!Array.isArray(run.pull_requests))return "missing_pr_event_context";
    const matches=run.pull_requests.filter(p=>object(p)&&p.number===context.pr_number);
    if(matches.length!==1)return "missing_or_ambiguous_pr_event";
    const pr=matches[0];
    if(pr.head?.repo?.id!==context.repository_id||pr.base?.repo?.id!==context.repository_id||
        pr.head?.ref!==context.head_ref||pr.base?.ref!==context.base_ref||pr.head?.sha!==head)
        return "wrong_pr_event_identity";
    if(pr.base?.sha!==context.expected_base)return "wrong_pr_event_base";
    return null;
}
function verify(snapshot) {
    if(!object(snapshot)||!exactSha(snapshot.expected_head)||!exactSha(snapshot.observed_branch_head))
        throw Error("Expected exact expected_head and observed_branch_head");
    const {expected_head:head,observed_branch_head:observed,expected,runs}=snapshot;
    if(!Array.isArray(expected)||expected.length===0||!Array.isArray(runs))
        throw Error("Expected nonempty gate policy and captured runs");
    const integration=integrationContext(snapshot,head);
    const workflowKeys=new Set();
    const requirements=new Map(),captured=new Map(),jobEvidence=snapshot.jobs_by_run??{};
    if(!object(jobEvidence))throw Error("Malformed job evidence");
    for(const row of expected){
        if(!object(row)||!positiveInteger(row.id)||!nonempty(row.name)||!nonempty(row.event))
            throw Error("Malformed required workflow");
        if(requirements.has(row.id))throw Error("Duplicate required workflow run");
        const jobs=row.required_jobs??[];
        if(!Array.isArray(jobs)||jobs.some(j=>!nonempty(j))||new Set(jobs).size!==jobs.length)
            throw Error("Malformed required jobs");
        if(integration){
            if(!positiveInteger(row.workflow_id)||!positiveInteger(row.expected_attempt)||
                !["push","pull_request"].includes(row.event)||jobs.length===0)
                throw Error("Strict policy requires workflow ID, attempt, event and jobs");
            const key=row.workflow_id+":"+row.event;
            if(workflowKeys.has(key))throw Error("Duplicate strict workflow identity");
            workflowKeys.add(key);
        }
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
            const contextError=integration?eventMatches(run,integration,head):null;
            if(run.head_sha!==head)result.reason="wrong_head";
            else if(run.name!==policy.name||run.event!==policy.event)result.reason="wrong_workflow_identity";
            else if(!positiveInteger(run.run_attempt))result.reason="missing_attempt";
            else if(integration&&run.workflow_id!==policy.workflow_id)result.reason="wrong_workflow_id";
            else if(integration&&run.run_attempt!==policy.expected_attempt)result.reason="wrong_expected_attempt";
            else if(contextError)result.reason=contextError;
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
                        if(!object(j)||!nonempty(j.name)||j.run_id!==id||j.run_attempt!==run.run_attempt||byName.has(j.name)||
                            (integration&&(j.head_sha!==head||j.head_branch!==integration.head_ref))){invalid=true;break;}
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
    const integrationMatches=!integration||(integration.base_matches&&integration.pr_matches);
    return {
        scope:"captured_ci_gate_identity_only_not_merge_or_runtime_approval",
        integration_context:integration?{pr_number:integration.pr_number,expected_base:integration.expected_base,
            observed_base:integration.observed_base,base_matches:integration.base_matches,
            pr_matches:integration.pr_matches}:null,
        strict_integration_matches:integration?integrationMatches:null,
        expected_head:head,observed_branch_head:observed,branch_matches:branchMatches,
        all_required_ci_success:branchMatches&&integrationMatches&&counts.pass===details.length,
        counts,details,
        ignored_unrequested_run_ids:[...captured.keys()].filter(id=>!requirements.has(id)),
        limits:["Only explicitly required run IDs are evaluated; the caller owns completeness of the policy.",
            "Captured API data are not a cryptographic attestation or proof of logs/artifacts.",
            "Re-read the branch, PR, target base and latest run attempt immediately before any merge.",
            "Strict context checks event metadata, not the checkout SHA, merge tree or artifact identity.",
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
