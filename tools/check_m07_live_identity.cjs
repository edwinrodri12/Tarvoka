'use strict';
// Independent live identity probe for exact native candidate 57a706cd; not a renderer or deployer.
// Native receipt 16701697137 SHA256 7768952a29e4487c977e3ed41b3f89d9d4144872fb18f045f0bf047aaa6904d3.
const BASE="https://edwinrodri12.github.io/Tarvoka/";
const ART={"scripts/ui/M07LandingShipV1.gd":"f9cf126253978cfa4ab1d8fe493251b74d365654abd6dbf818ce297e07429287","scripts/ui/M07InspectionSurfaceV16.gd":"2c204b8177bba39012fa17fb747e9675b4f7c5d088e4c5a3f99c9b8efbd7fd0c","scripts/ui/M07InspectionMechanismsV16.gd":"4c272e0aa57d47dc663e9232ad93726305bb956a692e571641965803f3122f3b","scripts/ui/M07InspectionDamageV16.gd":"c85336c5e39d9e388260fb371f4eee5effa24393140d15b107cfbe733589f2c9","scripts/ui/M07InspectionFinishV16.gd":"f45d6ca519ceb9ce60ca326bc628b7b44ea81fc1a853a6311aae85c9ca78efcc"};
const OLD="7c1645087b1df01cca15fc55a8921c2d9b8f8a3f92ce37f0c1c796a3702e4ace";
const SURFACE="scripts/ui/M07InspectionSurfaceV16.gd";
const PATHS=["scripts/ui/M07LandingShipV1.gd","scripts/ui/M07InspectionSurfaceV16.gd","scripts/ui/M07InspectionMechanismsV16.gd","scripts/ui/M07InspectionDamageV16.gd","scripts/ui/M07InspectionFinishV16.gd","scripts/ui/M07StudioControlsV1.gd","scripts/ui/M07StudioFrameV16.gd","scripts/ui/CampUnifiedStudioAdapterV1.gd"];
function classify(m){
 const hex=(s,n)=>typeof s==="string"&&s.length===n&&/^[a-f0-9]+$/.test(s);
 if(!m||typeof m!=="object"||!hex(m.source_commit,40)||!hex(m.bundle_sha256,64))throw Error("Invalid manifest identity");
 const result={source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,expected_surface_sha256:ART[SURFACE],served_surface_sha256:null,status:"legacy-or-missing-inspection",webgl_verified:false};
 const h=m.m07_inspection_sources_sha256;
 if(!h&&!m.m07_inspection_revision&&!m.m07_inspection_profile)return result;
 if(m.m07!=="V1.5"||m.m07_entry!=="?unidad=m07"||m.m07_inspection_revision!=="V1.6"||m.m07_inspection_profile!=="1.6-weather-glass"||!h||Object.keys(h).length!==PATHS.length||!PATHS.every(p=>Object.hasOwn(h,p)&&hex(h[p],64))||m.m07_source_sha256!==h[PATHS[0]]||m.m07_controls_sha256!==h["scripts/ui/M07StudioControlsV1.gd"])throw Error("Invalid or incomplete M07 inspection identity");
 result.served_surface_sha256=h[SURFACE];
 const mismatches=Object.keys(ART).filter(p=>ART[p]!==h[p]);
 result.mismatched_art_sources=mismatches;
 result.status=!mismatches.length?"latest-art-manifest":mismatches.length===1&&mismatches[0]===SURFACE&&h[SURFACE]===OLD?"previous-v16-art":"different-art";
 return result;
}
function selfTest(){
 const h=Object.fromEntries(PATHS.map(p=>[p,ART[p]||"a".repeat(64)]));
 const m={source_commit:"a".repeat(40),bundle_sha256:"b".repeat(64),m07:"V1.5",m07_entry:"?unidad=m07",m07_inspection_revision:"V1.6",m07_inspection_profile:"1.6-weather-glass",m07_source_sha256:h[PATHS[0]],m07_controls_sha256:h["scripts/ui/M07StudioControlsV1.gd"],m07_inspection_sources_sha256:h};
 const clone=()=>JSON.parse(JSON.stringify(m));
 let count=0;
 function eq(c,w){if(classify(c).status!==w)throw Error("fixture "+w);count++}
 eq(clone(),"latest-art-manifest");let a=clone();a.source_commit="c".repeat(40);eq(a,"latest-art-manifest");
 a=clone();a.m07_inspection_sources_sha256[SURFACE]=OLD;eq(a,"previous-v16-art");
 a.m07_inspection_sources_sha256["scripts/ui/M07InspectionDamageV16.gd"]="d".repeat(64);eq(a,"different-art");
 a=clone();a.m07_inspection_sources_sha256[SURFACE]="e".repeat(64);eq(a,"different-art");
 a=clone();delete a.m07_inspection_sources_sha256;delete a.m07_inspection_revision;delete a.m07_inspection_profile;eq(a,"legacy-or-missing-inspection");
 const negatives=[x=>delete x.bundle_sha256,x=>delete x.m07_inspection_sources_sha256[SURFACE],x=>x.m07_inspection_sources_sha256.other="a".repeat(64),x=>x.m07_inspection_profile="legacy",x=>x.m07_controls_sha256="d".repeat(64),x=>x.m07_entry="?unidad=m01",x=>delete x.m07_inspection_sources_sha256];
 for(const edit of negatives){a=clone();edit(a);let reject=false;try{classify(a)}catch{reject=true}if(!reject)throw Error("negative accepted");count++}
 return {fixtures:count};
}
async function main(){
 const {createHash}=require('node:crypto'),fs=require('node:fs');
 const args=process.argv.slice(2);
 if(args.length===1&&args[0]==='--self-test'){console.log(JSON.stringify(selfTest()));return;}
 if(!(args.length===0||(args.length===1&&args[0]==='--verify-pck')||(args.length===2&&args[0]==='--manifest')))throw Error('usage: node tools/check_m07_live_identity.cjs [--verify-pck | --manifest FILE | --self-test]');
 const token=Date.now().toString();
 const fetchFresh=async (name,timeout)=>{
   const u=new URL(name,BASE);u.searchParams.set('m07_probe',token);
   const r=await fetch(u,{cache:'no-store',headers:{'Cache-Control':'no-cache'},redirect:'error',signal:AbortSignal.timeout(timeout)});
   if(!r.ok||!r.body)throw Error(name+' HTTP '+r.status);return r;
 };
 async function readLimited(response,limit,consume){
   const reader=response.body.getReader();let size=0;
   try{while(true){const {done,value}=await reader.read();if(done)break;size+=value.byteLength;if(size>limit)throw Error('response exceeds size limit');consume(value)}}finally{await reader.cancel().catch(()=>{})}
   return size;
 }
 const local=args[0]==='--manifest';let chunks=[];
 if(local){if(fs.statSync(args[1]).size>65536)throw Error('manifest exceeds size limit');chunks=[fs.readFileSync(args[1])];}
 else await readLimited(await fetchFresh('studio-version.json',30000),65536,b=>chunks.push(Buffer.from(b)));
 const result=classify(JSON.parse(Buffer.concat(chunks).toString('utf8')));
 result.mode=local?'local-manifest-only':'live-manifest';result.pck_verified=false;
 if(args[0]==='--verify-pck'&&result.status==='latest-art-manifest'){
   const hash=createHash('sha256');
   result.pck_bytes=await readLimited(await fetchFresh('index.pck',180000),512*1024*1024,b=>hash.update(b));
   if(hash.digest('hex')!==result.bundle_sha256)throw Error('served PCK differs from served manifest');
   result.pck_verified=true;
 }
 console.log(JSON.stringify(result,null,2));
 if(result.status!=='latest-art-manifest')process.exitCode=2;
}
module.exports={classify,selfTest};
if(require.main===module)main().catch(e=>{console.error(e.message);process.exitCode=1;});
