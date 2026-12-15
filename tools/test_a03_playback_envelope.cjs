'use strict';
// Numerical review of the exact source presentation envelope; not Godot.
function audit(source,controller){
  const require=(v,m)=>{if(!v)throw Error(m)};
  const threshold=Number(source.match(/const CONSUME_AT:float=([0-9.]+)/)?.[1]);
  require(threshold>0&&threshold<.5,'Invalid retirement phase');
  for(const snippet of [
    'var before_consume:bool=consuming and phase<CONSUME_AT',
    'body.visible=before_consume or (stage<4 and not consuming)',
    'smoothstep(0.0,CONSUME_AT,phase)',
    'body.position.y=-0.16*settle',
    'body.rotation.z=0.18*settle',
    'clampf((phase-CONSUME_AT)/(1.0-CONSUME_AT),0.0,1.0)',
    'active=not before_consume and envelope>0.001',
    'puff.visible=active and (stage>=3 or i<2)',
    'flash.visible=((consuming and not before_consume) or (kind=="impact" and stage<4)) and envelope>0.001',
    'if int(root.get_meta("a03_stage",-1))!=stage:',
    '(kind=="destroy" and stage!=4) or (stage==4 and kind in ["move","impact"])'
  ])require(source.includes(snippet),'Missing exact pose contract: '+snippet);
  for(const snippet of [
    '_elapsed+minf(delta,duration-_elapsed)',
    'if not _valid() or not _active or _paused or not is_finite(delta) or delta<=0.0:',
    'if not _apply(actor):',
    '_actor=actor',
    '_completed_id=_playback_id',
    'return Art.pose(actor,_kind if _active else "idle",_phase() if _active else _ambient_phase,_stage)',
    'if next>=duration and not _shown:',
    'next=duration*0.5',
    '_shown=_shown or next>0.0',
    'if not _valid() or _active or _stage not in [2,3] or not is_finite(delta) or delta<=0.0:',
    'var phase:float=fposmod(_ambient_phase+fposmod(delta,2.4)/2.4,1.0)',
    'if not Art.pose(_actor,"idle",phase,_stage):',
    '_ambient_phase=phase',
    'var next_stage:int=4 if kind=="destroy" else _stage'
  ])require(controller.includes(snippet),'Missing playback contract: '+snippet);
  const smooth=t=>t*t*(3-2*t),clamp=t=>Math.max(0,Math.min(1,t));
  let visibleFrames=0,effectFrames=0,maxOffset=0,maxRotation=0,minPositiveScale=Infinity,maxScale=0,overlap=0;
  for(let i=0;i<=10000;i++){
    const phase=i/10000,before=phase<threshold,settle=smooth(clamp(phase/threshold)),
      fx=clamp((phase-threshold)/(1-threshold)),env=Math.sin(Math.PI*fx),active=!before&&env>.001;
    if(before)visibleFrames++;
    if(active)effectFrames++;
    if(before&&active)overlap++;
    if(before){maxOffset=Math.max(maxOffset,.16*settle);maxRotation=Math.max(maxRotation,.18*settle);}
    for(let j=0;j<3;j++){
      const size=.16+.085*j+.17*env;
      const scale=[size*(.86+.08*j),size*(1.18+.10*fx),size];
      require(scale.every(x=>Number.isFinite(x)&&x>0),'Invalid effect scale');
      minPositiveScale=Math.min(minPositiveScale,...scale);maxScale=Math.max(maxScale,...scale);
    }
  }
  require(visibleFrames>0&&effectFrames>0&&overlap===0&&maxOffset<=.16&&maxRotation<=.18,'Visual retirement bounds');
  require(Math.sin(Math.PI*clamp((1-threshold)/(1-threshold)))<=.001,'Terminal effect clearance');
  // Independent numerical checks of frame clamping and ambient wrap.
  // This is a mathematical model of the source expressions, not Godot.
  const advance=(elapsed,delta,duration,shown)=>{
    let next=elapsed+Math.min(delta,duration-elapsed);
    if(next>=duration&&!shown)next=duration*.5;
    return {next,complete:next>=duration,shown:shown||next>0};
  };
  let slowFrameSamples=0,ambientSamples=0;
  for(const duration of [2.4,1.0,1.8]){
    for(let i=1;i<=200;i++){
      const delta=duration*i;
      const initial=advance(0,delta,duration,false);
      require(initial.next===duration*.5&&!initial.complete&&initial.shown,'Skipped first visible frame');
      const final=advance(initial.next,delta,duration,initial.shown);
      require(final.complete&&final.next===duration,'Incomplete slow action');
      slowFrameSamples++;
    }
  }
  const ambient=(phase,delta)=>((phase+(delta%2.4)/2.4)%1+1)%1;
  for(let i=0;i<100;i++)for(let j=1;j<=100;j++){
    const prior=i/100,delta=j*.037,wrapped=ambient(prior,delta);
    require(wrapped>=0&&wrapped<1,'Ambient phase outside bounds');
    const cycle=ambient(prior,delta+2.4*10);
    require(Math.min(Math.abs(cycle-wrapped),1-Math.abs(cycle-wrapped))<1e-10,'Ambient phase not periodic');
    ambientSamples++;
  }
  return {slow_frame_samples:slowFrameSamples,ambient_wrap_samples:ambientSamples,phase_samples:10001,visible_before_retirement:visibleFrames,active_effect_samples:effectFrames,overlap_samples:overlap,max_offset:maxOffset,max_rotation:maxRotation,min_fx_scale:minPositiveScale,max_fx_scale:maxScale,scope:'source contract and numerical envelope; not native execution'};
}
function selfTest(source,controller){
  const mutations=[
    ['consume out of bounds','const CONSUME_AT:float=0.28','const CONSUME_AT:float=1.0'],
    ['vanish at start','body.visible=before_consume or','body.visible=false or'],
    ['remove effect gate','active=not before_consume and envelope>0.001','active=true'],
    ['material churn','if int(root.get_meta("a03_stage",-1))!=stage:','if true:'],
    ['invalid retired move','stage==4 and kind in ["move","impact"]','stage==5 and kind in ["move","impact"]']
  ];
  const controllerMutations=[
    ['unbounded frame delta','_elapsed+minf(delta,duration-_elapsed)','_elapsed+delta'],
    ['false completion','_completed_id=_playback_id','_completed_id=0'],
    ['resume despite pause',' or _paused or ',' or false or '],
    ['reset phase on LOD','return Art.pose(actor,_kind if _active else "idle",_phase() if _active else _ambient_phase,_stage)','return Art.pose(actor,"idle",0.0,_stage)'],
    ['skip first frame','if next>=duration and not _shown:','if false:'],
    ['no interior phase','next=duration*0.5','next=duration'],
    ['forgot presented phase','_shown=_shown or next>0.0','_shown=false'],
    ['ambient overrides action','if not _valid() or _active or _stage not in [2,3]','if not _valid() or _stage not in [2,3]'],
    ['ambient resets instead of wrapping','var phase:float=fposmod(_ambient_phase+fposmod(delta,2.4)/2.4,1.0)','var phase:float=0.0'],
    ['ambient clock discarded','_ambient_phase=phase','_ambient_phase=0.0']
  ];
  const results=[];
  for(const [name,a,b] of mutations){if(!source.includes(a))throw Error('fixture missing '+name);let rejected=false;try{audit(source.replace(a,b),controller)}catch(e){rejected=true}if(!rejected)throw Error('accepted '+name);results.push(name)}
  for(const [name,a,b] of controllerMutations){if(!controller.includes(a))throw Error('fixture missing '+name);let rejected=false;try{audit(source,controller.replace(a,b))}catch(e){rejected=true}if(!rejected)throw Error('accepted '+name);results.push(name)}
  return results;
}
if(require.main===module){const fs=require('node:fs'),path=require('node:path');const read=n=>fs.readFileSync(path.resolve(__dirname,'../scripts/ui/'+n+'.gd'),'utf8');const a=read('A03LoiteringArtV1'),b=read('A03InspectionPlaybackV1');console.log(JSON.stringify({proof:audit(a,b),mutations:selfTest(a,b)},null,2));}
module.exports={audit,selfTest};
