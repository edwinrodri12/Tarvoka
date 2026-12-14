'use strict';
// QA-only Web Audio destination observation. Never resumes the context,
// plays a cue, changes gain or supplies a synthetic game action.
function installStudioAudioProbe(){
  const proto=AudioNode.prototype;
  const connect=proto.connect, disconnect=proto.disconnect;
  const taps=[];
  const contexts=new Set();
  const errors=[];
  const LIMIT=64;
  let samples=[];
  let sampleOverflow=false;
  let tapOverflow=false;
  proto.connect=function(...args){
    const result=connect.apply(this,args);
    const destination=args[0],output=args[1]??0;
    if(destination===this.context.destination){
      contexts.add(this.context);
      if(!taps.some(t=>t.source===this&&t.output===output)){
        if(taps.length>=LIMIT){tapOverflow=true;return result;}
        try{
          const analyser=this.context.createAnalyser();
          analyser.fftSize=2048;
          connect.call(this,analyser,output,0);
          taps.push({source:this,output,analyser,buffer:new Float32Array(analyser.fftSize)});
        }catch(error){errors.push(String(error));}
      }
    }
    return result;
  };
  proto.disconnect=function(...args){
    const result=disconnect.apply(this,args);
    for(let i=taps.length-1;i>=0;i--){
      const t=taps[i];
      if(t.source!==this)continue;
      const all=args.length===0, port=typeof args[0]==='number'&&args[0]===t.output;
      const destination=args[0]===this.context.destination&&(args.length<2||args[1]===t.output);
      if(!all&&!port&&!destination)continue;
      // Broad disconnect already removed the tee. Destination-specific
      // disconnect must retire it separately, so it cannot fake audio.
      if(destination){try{disconnect.call(this,t.analyser,t.output,0);}catch(error){errors.push(String(error));}}
      taps.splice(i,1);
    }
    return result;
  };
  function sample(){
    let peak=0,rms=0,runningTaps=0;
    for(const t of taps){
      if(t.source.context.state!=='running')continue;
      try{
        t.analyser.getFloatTimeDomainData(t.buffer);
        runningTaps++;
        let sum=0,p=0;
        for(const value of t.buffer){sum+=value*value;p=Math.max(p,Math.abs(value));}
        peak=Math.max(peak,p);
        rms=Math.max(rms,Math.sqrt(sum/t.buffer.length));
      }catch(error){if(errors.length<64)errors.push(String(error));}
    }
    if(samples.length<6000)samples.push({ms:performance.now(),peak,rms,runningTaps});
    else sampleOverflow=true;
  }
  setInterval(sample,20);
  window.__tarvokaAudioProbe={
    begin(){samples=[];sampleOverflow=false;},
    report(){return {schema:2,contexts:[...contexts].map(c=>({state:c.state,rate:c.sampleRate})),
      taps:taps.length,errors:[...errors],overflow:tapOverflow||sampleOverflow,samples:[...samples]};}
  };
}

const assert=require('node:assert/strict');
function summarize(report){
  assert(report&&report.schema===2&&Array.isArray(report.samples)&&report.samples.length>=8,'insufficient real Web Audio samples');
  assert.deepEqual(report.errors,[],'audio probe errors');
  assert.equal(report.overflow,false,'audio observation exceeded bounded budget');
  assert(Number.isInteger(report.taps)&&report.taps>=0&&report.taps<=64&&Array.isArray(report.contexts),'invalid destination inventory');
  assert(report.samples.every((s,i,a)=>Number.isFinite(s.ms)&&(!i||s.ms>a[i-1].ms)&&Number.isFinite(s.peak)&&Number.isFinite(s.rms)&&s.peak>=0&&s.rms>=0&&s.rms<=s.peak+1e-7&&Number.isInteger(s.runningTaps)&&s.runningTaps>=0&&s.runningTaps<=64&&(s.runningTaps>0||s.peak===0&&s.rms===0)),'invalid PCM observation');
  assert(report.samples.at(-1).ms-report.samples[0].ms>=100,'insufficient observation duration');
  const audible=report.samples.filter(s=>s.runningTaps>0&&s.peak>=.003&&s.rms>=.0003);
  return {sample_count:report.samples.length,signal_samples:audible.length,
    observed_samples:report.samples.filter(s=>s.runningTaps>0).length,
    peak:Math.max(...report.samples.map(s=>s.peak)),rms:Math.max(...report.samples.map(s=>s.rms)),
    contexts:report.contexts,taps:report.taps};
}
function activeDestination(result){
  return result.taps>0&&result.contexts.some(c=>c.state==='running'&&c.rate>=8000);
}
function requireSignal(report){
  const result=summarize(report);
  assert(activeDestination(result),'Web Audio destination not active');
  assert(result.signal_samples>=2,'no sustained nonzero destination signal');
  return result;
}
function requireQuiet(report,{requireActive=false}={}){
  const result=summarize(report);
  if(requireActive){
    assert(activeDestination(result),'cannot certify silence without an active destination');
    assert.equal(result.observed_samples,result.sample_count,'destination observation interrupted during silence window');
  }
  assert.equal(result.signal_samples,0,'unexpected destination signal during idle');
  return result;
}
module.exports={installStudioAudioProbe,requireSignal,requireQuiet};
