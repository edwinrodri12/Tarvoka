#!/usr/bin/env node
"use strict";
// Original TARVOKA placeholder compositions and sound effects; no samples.
// Run node tools/generate_audio_v1.cjs --verify to compare committed WAV files.
function generateAudio() {
  const rate=22050, tau=Math.PI*2;
  const midi=n=>440*Math.pow(2,(n-69)/12);
  const smooth=x=>{x=Math.max(0,Math.min(1,x));return x*x*(3-2*x)};
  const env=(t,d,a,r)=>smooth(t/a)*smooth((d-t)/r);
  const tone=(f,t)=>Math.sin(tau*f*t)+.24*Math.sin(tau*2*f*t)+.10*Math.sin(tau*3*f*t);
  let seed=0x4a2b1593;
  const noise=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/2147483648-1};
  function wav(duration,fn) {
    const n=Math.round(rate*duration), b=new Uint8Array(44+2*n),v=new DataView(b.buffer);
    const tag=(o,s)=>{for(let j=0;j<s.length;j++)b[o+j]=s.charCodeAt(j)};
    tag(0,"RIFF");v.setUint32(4,b.length-8,true);tag(8,"WAVE");tag(12,"fmt ");v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);v.setUint32(24,rate,true);v.setUint32(28,rate*2,true);v.setUint16(32,2,true);v.setUint16(34,16,true);tag(36,"data");v.setUint32(40,2*n,true);
    let peak=0,sum=0,clipped=0;
    for(let i=0;i<n;i++){const t=i/rate, x=fn(t)*env(t,(n-1)/rate,.008,.012);if(Math.abs(x)>1)clipped++;const p=Math.round(Math.max(-.98,Math.min(.98,x))*32767);v.setInt16(44+2*i,p,true);peak=Math.max(peak,Math.abs(p));sum+=p*p}
    if(clipped||peak<1000||peak>30000||v.getInt16(44,true)!==0||v.getInt16(b.length-2,true)!==0)throw Error("bad audio dynamics");
    return {bytes:b,stats:{seconds:n/rate,frames:n,peak,rms:Math.round(Math.sqrt(sum/n)),clipped}};
  }
  const chords=[[50,57,62,65],[46,53,58,62],[48,55,60,64],[45,52,57,60],[50,57,62,65],[53,60,65,69],[46,53,58,65],[45,52,57,64]];
  const melody=[[74,69,72,77],[74,70,69,65],[72,67,71,76],[69,64,67,72],[74,77,81,76],[77,72,74,81],[77,74,70,65],[76,72,69,64]];
  const music=battle=>wav(16,t=>{
    const bar=Math.min(7,Math.floor(t/2)),bt=t-bar*2, chord=chords[bar];
    let pad=0;
    for(let j=0;j<chord.length;j++){const f=midi(chord[j]);pad+=.052*(Math.sin(tau*f*bt)+.28*Math.sin(tau*f*1.003*bt)+.15*Math.sin(tau*2*f*bt))*env(bt,2,.18,.20)}
    const beat=Math.floor(bt/.5),p=bt-beat*.5, eighth=Math.floor(bt/.25),ep=bt-eighth*.25;
    const bass=.105*tone(midi(chord[0]-12),p)*env(p,.5,.015,.14);
    const note=melody[bar][Math.min(3,beat)];
    const lead=.075*tone(midi(note),p)*env(p,.5,.035,.19);
    const arp=.048*tone(midi(chord[eighth%4]+12),ep)*env(ep,.25,.008,.10);
    const kick=battle&&beat%2===0?.16*Math.sin(tau*(48*p+18*(1-Math.exp(-20*p))/20))*Math.exp(-18*p):0;
    const hat=battle?.027*noise()*Math.exp(-50*ep):0;
    return pad+bass*(battle?1:.65)+lead+arp*(battle?1:.65)+kick+hat;
  });
  const results={menu_loop:music(false),battle_loop:music(true)};
  results.ui_accept=wav(.16,t=>.22*tone(t<.065?660:880,t)*Math.exp(-9*t));
  results.ui_cancel=wav(.18,t=>.19*tone(580-1300*t,t)*Math.exp(-9*t));
  results.ui_denied=wav(.25,t=>.19*(Math.sin(tau*185*t)+.3*Math.sin(tau*247*t))*Math.exp(-5*t));
  results.move=wav(.28,t=>.12*(tone(105+70*t,t)+.5*noise())*Math.exp(-7*t));
  results.attack=wav(.36,t=>.23*(.6*noise()+.4*Math.sin(tau*95*t))*Math.exp(-11*t)+.05*Math.sin(tau*46*t)*Math.exp(-5*t));
  results.impact=wav(.48,t=>.23*(.45*noise()+.55*Math.sin(tau*(65*t-20*t*t)))*Math.exp(-7*t));
  results.turn=wav(.43,t=>.13*tone(t<.19?392:523.25,t)*Math.exp(-3*t));
  results.victory=wav(1.6,t=>{const notes=[62,65,69,74],idx=Math.min(3,Math.floor(t/.4)),p=t-idx*.4;return .18*tone(midi(notes[idx]),p)*env(p,.4,.025,.10)+.04*tone(midi(50),t)*env(t,1.6,.05,.3)});
  results.defeat=wav(1.6,t=>{const notes=[65,62,58,50],idx=Math.min(3,Math.floor(t/.4)),p=t-idx*.4;return .16*tone(midi(notes[idx]),p)*env(p,.4,.035,.13)});
  // Separate 16-bar narrative theme; preserve all V1 waveform generation.
  const storyChords=[[50,57,62,65],[46,53,60,65],[53,60,65,69],[48,55,60,64],
    [50,57,62,65],[43,50,55,62],[46,53,58,65],[45,52,57,64],
    [50,57,62,69],[53,60,65,69],[55,62,67,70],[48,55,60,67],
    [46,53,58,65],[43,50,55,62],[45,52,57,64],[45,52,57,62]];
  const storyNotes=[[74,77,81,77],[70,74,77,72],[69,72,77,81],[76,72,67,72],
    [74,77,81,84],[79,74,70,67],[70,74,77,82],[76,72,69,64],
    [74,81,77,74],[77,81,84,81],[79,82,86,82],[84,79,76,72],
    [77,74,70,65],[67,70,74,79],[76,72,69,64],[69,72,74,69]];
  results.campaign_loop=wav(32,t=>{
    const bar=Math.min(15,Math.floor(t/2)),bt=t-bar*2,ch=storyChords[bar];
    let pad=0;
    for(let i=0;i<ch.length;i++){const f=midi(ch[i]);pad+=.048*(Math.sin(tau*f*bt)+.20*Math.sin(tau*f*1.002*bt)+.12*Math.sin(tau*2*f*bt))*env(bt,2,.25,.30)}
    const beat=Math.min(3,Math.floor(bt/.5)),p=bt-beat*.5;
    const note=storyNotes[bar][beat],lead=.083*(Math.sin(tau*midi(note)*p)+.18*Math.sin(tau*midi(note)*2*p))*env(p,.5,.04,.21);
    const bass=.10*tone(midi(ch[0]-12),bt)*env(bt,2,.035,.29);
    const eighth=Math.floor(bt/.25),ep=bt-eighth*.25;
    const arp=(bar>=8?.048:.027)*tone(midi(ch[(eighth+bar)%4]+12),ep)*env(ep,.25,.02,.115);
    return pad+lead+bass+arp;
  });
  return results;
}
module.exports={generateAudio};
if(require.main===module){
 const fs=require("node:fs"),path=require("node:path"),assert=require("node:assert/strict");
 const root=path.resolve(__dirname,"../assets/audio/v1"),verify=process.argv[2]==="--verify";
 if(!verify&&process.argv[2]!=="--write")throw Error("Use --verify or --write");
 if(!verify)fs.mkdirSync(root,{recursive:true});
 const result={};
 for(const [name,item] of Object.entries(generateAudio())){
  const target=path.join(root,name+".wav"),buffer=Buffer.from(item.bytes);
  if(verify)assert.deepEqual(fs.readFileSync(target),buffer,name+" WAV drift");
  else fs.writeFileSync(target,buffer);
  result[name]=item.stats;
 }
 console.log(JSON.stringify(result,null,2));
}
