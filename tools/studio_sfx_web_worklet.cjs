'use strict';
// QA-only audio-thread meter. No audio output, resume, gain change or game input.
function meterSource(){return `
class TarvokaDestinationMeter extends AudioWorkletProcessor {
  constructor(){super();this.rows=[];this.reset();this.port.onmessage=({data})=>{
    const {id,start,end}=data;
    this.port.postMessage({id,overflow:this.rows.length===6000&&start<this.rows[0].start,
      rows:this.rows.filter(r=>r.start>=start&&r.end<=end)});
  };}
  reset(){this.start=-1;this.peak=0;this.squares=0;this.count=0;this.blocks=0;this.observed=true;}
  process(inputs){
    const channels=inputs[0]||[];
    if(this.start<0)this.start=currentFrame;
    this.observed=this.observed&&channels.length>0;
    for(const channel of channels)for(const value of channel){
      this.peak=Math.max(this.peak,Math.abs(value));this.squares+=value*value;this.count++;
    }
    this.blocks++;
    if(this.blocks===8){
      const end=currentFrame+(channels[0]?.length||128);
      this.rows.push({start:this.start,end,peak:this.peak,rms:this.count?Math.sqrt(this.squares/this.count):0,runningTaps:this.observed?1:0});
      if(this.rows.length>6000)this.rows.shift();this.reset();
    }
    return true;
  }
}
registerProcessor('tarvoka-destination-meter-v1',TarvokaDestinationMeter);
`;}
function installStudioWorkletProbe(source){
  const proto=AudioNode.prototype,connect=proto.connect,disconnect=proto.disconnect;
  const contexts=new Map(),edges=[],errors=[];
  let overflow=false,windowState=null,serial=0;
  const fault=e=>{if(errors.length<64)errors.push(String(e));};
  function monitor(context){
    if(contexts.has(context))return contexts.get(context);
    const m={context,node:null,pending:new Map()};contexts.set(context,m);
    context.addEventListener('statechange',()=>{
      if(windowState?.meter!==m)return;
      if(context.state==='running')windowState.startedRunning=true;
      else if(windowState.startedRunning)fault('audio context stopped inside observation');
    });
    m.ready=(async()=>{
      if(!context.audioWorklet)throw Error('secure AudioWorklet unavailable');
      const url=URL.createObjectURL(new Blob([source],{type:'text/javascript'}));
      try{await context.audioWorklet.addModule(url);}finally{URL.revokeObjectURL(url);}
      m.node=new AudioWorkletNode(context,'tarvoka-destination-meter-v1',{numberOfInputs:1,numberOfOutputs:0});
      m.node.onprocessorerror=()=>fault('destination meter processor error');
      m.node.port.onmessage=({data})=>{const done=m.pending.get(data.id);if(done){m.pending.delete(data.id);done(data);}};
      for(const e of edges)if(e.context===context&&!e.attached){connect.call(e.source,m.node,e.output,0);e.attached=true;}
    })().catch(fault);
    return m;
  }
  proto.connect=function(...args){
    const result=connect.apply(this,args),output=args[1]??0;
    if(args[0]===this.context.destination&&!edges.some(e=>e.source===this&&e.output===output)){
      if(edges.length>=64){overflow=true;return result;}
      const e={source:this,output,context:this.context,attached:false};edges.push(e);
      const m=monitor(this.context);
      if(m.node){try{connect.call(this,m.node,output,0);e.attached=true;}catch(error){fault(error);}}
    }
    return result;
  };
  proto.disconnect=function(...args){
    const result=disconnect.apply(this,args);
    for(let i=edges.length-1;i>=0;i--){
      const e=edges[i];if(e.source!==this)continue;
      const all=args.length===0,port=typeof args[0]==='number'&&args[0]===e.output;
      const dest=args[0]===this.context.destination&&(args.length<2||args[1]===e.output);
      if(!all&&!port&&!dest)continue;
      if(dest&&e.attached){try{disconnect.call(this,contexts.get(e.context).node,e.output,0);}catch(error){fault(error);}}
      edges.splice(i,1);
      if(windowState?.meter===contexts.get(e.context)&&windowState.startedRunning&&!edges.some(other=>other.context===e.context))fault('destination disconnected inside observation');
    }
    return result;
  };
  async function ready(){await Promise.all([...contexts.values()].map(m=>m.ready));}
  function frame(c){return Math.round(c.currentTime*c.sampleRate);}
  function state(){return [...contexts.keys()].map(c=>({state:c.state,rate:c.sampleRate}));}
  function active(){return [...contexts.values()].filter(m=>m.context.state==='running'&&edges.some(e=>e.context===m.context&&e.attached));}
  setInterval(()=>{
    if(windowState&&active().length===0){
      if(windowState.inactive.length<6000)windowState.inactive.push({ms:performance.now(),peak:0,rms:0,runningTaps:0});else overflow=true;
    }
  },20);
  window.__tarvokaAudioProbe={
    async begin(){await ready();const attached=[...contexts.values()].filter(m=>edges.some(e=>e.context===m.context&&e.attached));
      if(attached.length>1)fault('multiple destination contexts');
      const meter=attached[0]||null;windowState={meter,start:meter?frame(meter.context):0,inactive:[],startedRunning:active().length>0};},
    async report(){
      await ready();const w=windowState;if(!w)throw Error('audio observation was not started');
      const a=active();let samples=w.inactive,mode='inactive';
      if(w.meter){
        mode='worklet';const m=w.meter,c=m.context;
        if(c.state!=='running'||a.length!==1||a[0]!==m){
          if(!w.startedRunning&&c.state==='suspended'&&frame(c)===w.start){mode='inactive';samples=w.inactive;}
          else{fault('destination disconnected or suspended during observation');samples=[];}
        }
        else{
          const id=++serial,end=frame(c);
          const data=await new Promise((resolve,reject)=>{
            const timer=setTimeout(()=>{m.pending.delete(id);reject(Error('audio-thread snapshot timeout'));},10000);
            m.pending.set(id,data=>{clearTimeout(timer);resolve(data);});m.node.port.postMessage({id,start:w.start,end});
          });
          if(data.overflow)overflow=true;
          samples=data.rows.map(r=>({ms:r.end/c.sampleRate*1000,peak:r.peak,rms:r.rms,runningTaps:r.runningTaps}));
        }
      }else if(a.length)fault('destination became active inside inactive observation');
      return {schema:2,mode,contexts:state(),taps:edges.length,errors:[...errors],overflow,samples};
    }
  };
}
module.exports={meterSource,installStudioWorkletProbe};
