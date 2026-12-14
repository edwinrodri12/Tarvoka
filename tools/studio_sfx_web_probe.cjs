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
  let overflow=false;
  proto.connect=function(...args){
    const result=connect.apply(this,args);
    const destination=args[0],output=args[1]??0;
    if(destination===this.context.destination){
      contexts.add(this.context);
      if(!taps.some(t=>t.source===this&&t.output===output)){
        if(taps.length>=LIMIT){overflow=true;return result;}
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
    let peak=0,rms=0;
    for(const t of taps){
      if(t.source.context.state!=='running')continue;
      t.analyser.getFloatTimeDomainData(t.buffer);
      let sum=0,p=0;
      for(const value of t.buffer){sum+=value*value;p=Math.max(p,Math.abs(value));}
      peak=Math.max(peak,p);
      rms=Math.max(rms,Math.sqrt(sum/t.buffer.length));
    }
    if(samples.length<6000)samples.push({ms:performance.now(),peak,rms});
    else overflow=true;
  }
  setInterval(sample,20);
  window.__tarvokaAudioProbe={
    begin(){samples=[];overflow=false;},
    report(){return {contexts:[...contexts].map(c=>({state:c.state,rate:c.sampleRate})),
      taps:taps.length,errors:[...errors],overflow,samples:[...samples]};}
  };
}

const assert=require('node:assert/strict');
function summarize(report){
  assert(report&&Array.isArray(report.samples)&&report.samples.length>=8,'insufficient real Web Audio samples');
  assert.deepEqual(report.errors,[],'audio probe errors');
  assert.equal(report.overflow,false,'audio observation exceeded bounded budget');
  assert(report.samples.every(s=>Number.isFinite(s.ms)&&Number.isFinite(s.peak)&&Number.isFinite(s.rms)&&s.peak>=0&&s.rms>=0&&s.rms<=s.peak+1e-7),'invalid PCM observation');
  const audible=report.samples.filter(s=>s.peak>=.003&&s.rms>=.0003);
  return {sample_count:report.samples.length,signal_samples:audible.length,
    peak:Math.max(...report.samples.map(s=>s.peak)),rms:Math.max(...report.samples.map(s=>s.rms)),
    contexts:report.contexts,taps:report.taps};
}
function requireSignal(report){
  const result=summarize(report);
  assert(result.contexts.some(c=>c.state==='running'&&c.rate>=8000),'Web Audio context never ran');
  assert(result.signal_samples>=2,'no sustained nonzero destination signal');
  return result;
}
function requireQuiet(report){
  const result=summarize(report);
  assert.equal(result.signal_samples,0,'unexpected destination signal during idle');
  return result;
}
module.exports={installStudioAudioProbe,requireSignal,requireQuiet};
