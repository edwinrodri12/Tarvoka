// Standalone evidence audit; Node 18+, no dependencies.
// Usage: node tools/audit_certified_map_league.mjs CERT_DIR COMPACT_DIR MEDIUM_DIR LARGE_DIR
// Each directory must contain commit.txt and maps.jsonl (certificate) or games.jsonl.
// Self-test data is synthetic; it is never counted as engine matches.
import { readFileSync } from "node:fs";
import { join } from "node:path";
const HISTORICAL_COMMIT = "63964b419cd24de54b6ccc5c8cd9986950263767";
function audit(cert, groups, expectedCommit = HISTORICAL_COMMIT) {
  const require = (ok, message) => { if (!ok) throw new Error(message); };
  const sizes = {compact:"10x8", medium:"24x18", large:"40x30"};
  const climates = ["rain","snow","clear","rain"];
  const seeds = [81140,81141,81142,81143,92840,92841,92842,92843,96000,96001,96002,96003];
  const digest = x => typeof x === "string" && /^[a-f0-9]{64}$/.test(x);
  const natural = x => Number.isSafeInteger(x) && x >= 0;
  const pair = x => Array.isArray(x) && x.length === 2 && x.every(natural);
  require(cert.commit === "83ca5c30941f5c8e40c4c47259492211fdaf3b88","wrong certificate commit");
  require(Array.isArray(cert.rows) && cert.rows.length === 36,"expected 36 certificates");
  const pins = new Map();
  for (const c of cert.rows) {
    const key = `${c.map}/${c.seed}`;
    require(Object.values(sizes).includes(c.map) && seeds.includes(c.seed) && !pins.has(key),`invalid/duplicate certificate ${key}`);
    require(c.template === c.seed % 4 && digest(c.terrain_sha256) && digest(c.initial_sha256),`invalid certificate identity ${key}`);
    require(c.disjoint_crossings_at_least >= 2 && Array.isArray(c.routes) && c.routes.length === 9,`missing routes ${key}`);
    const routeKeys = new Set();
    for (const r of c.routes) {
      require(["clear","rain","snow"].includes(r.weather) && ["foot","tracked","wheeled"].includes(r.traction),`invalid route ${key}`);
      const k = `${r.weather}/${r.traction}`;
      require(!routeKeys.has(k) && natural(r.nearest_relay_cost) && natural(r.farthest_objective_cost) && r.farthest_objective_cost >= r.nearest_relay_cost && natural(r.reachable) && r.reachable > 0,`invalid/duplicate route ${key}/${k}`);
      routeKeys.add(k);
    }
    pins.set(key,c.terrain_sha256);
  }
  const totals = () => ({starter:0,responder:0,censored:0,faction0:0,faction1:0});
  const overall = totals(), bySize = {}, byTemplate = {}, byFog = {}, byFirst = {};
  const pairs = new Map(), gameKeys = new Set();
  const inc = (bucket,r) => {
    bucket[r.initiative_outcome]++;
    if (r.winner !== -1) bucket[`faction${r.winner}`]++;
  };
  require(typeof expectedCommit === "string" && /^[a-f0-9]{40}$/.test(expectedCommit),"invalid expected game commit");
  require(Array.isArray(groups) && groups.length === 3,"expected three game artifacts");
  const seenSizes = new Set();
  for (const g of groups) {
    require(g.commit === expectedCommit,"wrong game commit");
    require(Array.isArray(g.rows) && g.rows.length === 16,"expected 16 records per artifact");
    const fixture = g.rows[0].fixture;
    require(Object.prototype.hasOwnProperty.call(sizes,fixture) && !seenSizes.has(fixture),"invalid/duplicate artifact fixture");
    seenSizes.add(fixture);
    bySize[fixture] = totals();
    for (const r of g.rows) {
      const key = `${fixture}/${r.seed}/${r.fog}/${r.first}`;
      require(r.fixture === fixture && r.dims === sizes[fixture] && [96000,96001,96002,96003].includes(r.seed) && !gameKeys.has(key),`wrong/duplicate game ${key}`);
      require(typeof r.fog === "boolean" && [0,1].includes(r.first) && r.template === r.seed-96000 && r.weather === climates[r.template],`wrong controls ${key}`);
      require(r.terrain_sha256 === pins.get(`${r.dims}/${r.seed}`) && digest(r.initial_sha256) && digest(r.final_sha256),`wrong digest ${key}`);
      require(r.adapted_side === 0 && pair(r.urgent_relays) && r.urgent_relays.every(x=>x===0),`unexpected policy activation ${key}`);
      require([-1,0,1].includes(r.winner) && natural(r.phases) && r.phases >= 1 && r.phases <= 60 && natural(r.actions),`invalid outcome counters ${key}`);
      const outcome = r.winner === -1 ? "censored" : r.winner === r.first ? "starter" : "responder";
      require(r.initiative_outcome === outcome && r.outcome === (r.winner===-1?"censored":r.winner===0?"adapted_win":"baseline_win"),`wrong outcome ${key}`);
      require(r.winner === -1 ? (r.stop === "idle" && r.phases >= 4 || r.stop === "phase_cap" && r.phases === 60) : r.stop === "victory",`wrong stopping reason ${key}`);
      for (const field of ["retreats","attacks","cpu_us","max_step_us","purchases","spend"]) require(pair(r[field]),`bad ${field} ${key}`);
      require(r.attacks[0]+r.attacks[1]+r.purchases[0]+r.purchases[1] <= r.actions,`orders exceed action count ${key}`);
      require(Array.isArray(r.opening_trace) && r.opening_trace.length >= 1 && r.opening_trace.length <= Math.min(4,r.phases),`bad opening trace ${key}`);
      let previous = [0,0], openingOrders = 0;
      r.opening_trace.forEach((t,i) => {
        require(t.phase === i+1 && t.side === (r.first+i)%2 && natural(t.orders) && (i !== 0 || t.orders <= 3),`bad opening phase ${key}/${i}`);
        for (const field of ["hp","live","cities","producers","credits","scores","purchases"]) require(pair(t[field]),`bad opening ${field} ${key}`);
        require(t.purchases.every((n,s)=>n>=previous[s] && n<=r.purchases[s]),`bad purchase progression ${key}`);
        previous = t.purchases; openingOrders += t.orders;
      });
      require(openingOrders <= r.actions,`bad opening order sum ${key}`);
      gameKeys.add(key);
      inc(overall,r); inc(bySize[fixture],r);
      inc(byTemplate[r.template] ??= totals(),r);
      inc(byFog[String(r.fog)] ??= totals(),r);
      inc(byFirst[r.first] ??= totals(),r);
      const pk = `${fixture}/${r.seed}/${r.fog}`;
      if (!pairs.has(pk)) pairs.set(pk,[]);
      pairs.get(pk).push(r);
    }
  }
  require(gameKeys.size === 48 && pairs.size === 24,"incomplete paired matrix");
  const sweeps = {starter:0,responder:0,split:0,censored:0};
  const pairDetails = [];
  for (const [key, games] of pairs) {
    require(games.length===2 && new Set(games.map(r=>r.first)).size===2,`missing mirrored initiative ${key}`);
    const outcomes = games.map(r=>r.initiative_outcome);
    const kind = outcomes.includes("censored")?"censored":outcomes[0]===outcomes[1]?outcomes[0]:"split";
    sweeps[kind]++;
    pairDetails.push({key,kind,outcomes:games.slice().sort((a,b)=>a.first-b.first).map(r=>r.initiative_outcome)});
  }
  return {games:gameKeys.size,certificates:pins.size,overall,bySize,byTemplate,byFog,byFirst,sweeps,pairDetails};
}

// A one-off integration check: same maps, rules and policies, so even one
// deterministic field changing is a regression. Timing is explicitly excluded.
function compareDeterministic(cert, historical, current, expectedCommit) {
  const baseline = audit(cert,historical);
  const candidate = audit(cert,current,expectedCommit);
  const stable = v => {
    if (Array.isArray(v)) return v.map(stable);
    if (v !== null && typeof v === "object") return Object.fromEntries(Object.keys(v).sort().map(k=>[k,stable(v[k])]));
    return v;
  };
  const index = groups => new Map(groups.flatMap(g=>g.rows).map(r=>{
    const {cpu_us,max_step_us,...deterministic}=r;
    return [`${r.fixture}/${r.seed}/${r.fog}/${r.first}`,JSON.stringify(stable(deterministic))];
  }));
  const a=index(historical),b=index(current),different=[];
  for (const [k,v] of a) if(b.get(k)!==v) different.push(k);
  if(a.size!==48 || b.size!==48 || different.length) throw Error("Deterministic league regression: "+different.join(", "));
  return {baselineCommit:HISTORICAL_COMMIT,candidateCommit:expectedCommit,exactGames:a.size,excludedFields:["cpu_us","max_step_us"],baseline,candidate};
}

function selfTest() {
  const hex = n => n.toString(16).padStart(64,"0");
  const sizes = {compact:"10x8",medium:"24x18",large:"40x30"};
  const seeds = [81140,81141,81142,81143,92840,92841,92842,92843,96000,96001,96002,96003];
  const cert = {commit:"83ca5c30941f5c8e40c4c47259492211fdaf3b88",rows:[]};
  for (const map of Object.values(sizes)) for (const seed of seeds) cert.rows.push({map,seed,template:seed%4,terrain_sha256:hex(seed),initial_sha256:hex(seed+1),disjoint_crossings_at_least:2,routes:["clear","rain","snow"].flatMap(weather=>["foot","tracked","wheeled"].map(traction=>({weather,traction,nearest_relay_cost:4,farthest_objective_cost:9,reachable:40})))});
  const groups = Object.entries(sizes).map(([fixture,dims])=>({commit:"63964b419cd24de54b6ccc5c8cd9986950263767",rows:[96000,96001,96002,96003].flatMap(seed=>[false,true].flatMap(fog=>[0,1].map(first=>{
    const template=seed-96000, winner=template===0?-1:template===1?first:template===2?1-first:0;
    return {fixture,dims,seed,fog,first,template,weather:["rain","snow","clear","rain"][template],terrain_sha256:hex(seed),initial_sha256:hex(seed+first),final_sha256:hex(seed+first+2),adapted_side:0,urgent_relays:[0,0],winner,phases:winner===-1?60:5,actions:4,initiative_outcome:winner===-1?"censored":winner===first?"starter":"responder",outcome:winner===-1?"censored":winner===0?"adapted_win":"baseline_win",stop:winner===-1?"phase_cap":"victory",retreats:[0,0],attacks:[1,0],cpu_us:[5,6],max_step_us:[3,4],purchases:[0,0],spend:[0,0],opening_trace:[{phase:1,side:first,orders:3,hp:[100,100],live:[1,1],cities:[0,0],producers:[1,1],credits:[200,200],scores:[0,0],purchases:[0,0]}]};
  })))}));
  const summary=audit(cert,groups);
  if(summary.games!==48||summary.overall.starter!==18||summary.overall.responder!==18||summary.overall.censored!==12||Object.values(summary.sweeps).some(n=>n!==6)) throw Error("wrong synthetic summary");
  const cases=[
    (c,g)=>g.pop(),(c,g)=>g[0].rows.pop(),(c,g)=>g[0].rows[1]=g[0].rows[0],
    (c,g)=>g[0].commit="wrong",(c,g)=>g[0].rows[0].terrain_sha256=hex(99),
    (c,g)=>g[0].rows[0].initiative_outcome="starter",(c,g)=>g[0].rows[0].opening_trace[0].orders=4,
    (c,g)=>g[0].rows[0].urgent_relays=[1,0],(c,g)=>g[0].rows[0].weather="snow",
    (c,g)=>c.rows[0].routes[1]=c.rows[0].routes[0],(c,g)=>c.rows[1]=c.rows[0],
    (c,g)=>g[0].rows[0].stop="victory",(c,g)=>g[0].rows[0].actions=-1,
    (c,g)=>g[0].rows[0].first=2,(c,g)=>g[0].rows[0].purchases=[-1,0]
  ];
  for(const mutate of cases){
    const c=JSON.parse(JSON.stringify(cert)),g=JSON.parse(JSON.stringify(groups));
    mutate(c,g);let rejected=false;try{audit(c,g)}catch{rejected=true}
    if(!rejected)throw Error("accepted malformed synthetic evidence");
  }
  const sha="0123456789abcdef0123456789abcdef01234567";
  const current=JSON.parse(JSON.stringify(groups)).reverse();
  for(const g of current){g.commit=sha;g.rows.reverse();for(const r of g.rows){r.cpu_us=[50,60];r.max_step_us=[30,40];}}
  if(compareDeterministic(cert,groups,current,sha).exactGames!==48) throw Error("timing/order independence failed");
  const comparisonCases=[
    g=>g[0].rows[0].final_sha256=hex(999999),
    g=>g[0].rows[0].unexpected_field=true,
    g=>g[0].commit=HISTORICAL_COMMIT,
    g=>g[0].rows[0].opening_trace[0].hp[0]++
  ];
  for(const mutate of comparisonCases){
    const g=JSON.parse(JSON.stringify(current));mutate(g);
    let rejected=false;try{compareDeterministic(cert,groups,g,sha)}catch{rejected=true}
    if(!rejected)throw Error("accepted changed deterministic evidence");
  }
  return {syntheticGames:48,negativeCases:cases.length,exactComparisonGames:48,comparisonNegativeCases:comparisonCases.length,summary:summary.overall};
}

function read(dir, file) {
  return {commit:readFileSync(join(dir,"commit.txt"),"utf8").trim(),rows:readFileSync(join(dir,file),"utf8").trim().split(/\r?\n/).map(line=>JSON.parse(line))};
}
const args=process.argv.slice(2);
if(args.length===1&&args[0]==="--self-test") console.log(JSON.stringify(selfTest(),null,2));
else if(args.length===4) console.log(JSON.stringify(audit(read(args[0],"maps.jsonl"),args.slice(1).map(dir=>read(dir,"games.jsonl"))),null,2));
else if(args.length===9&&args[0]==="--compare-current") console.log(JSON.stringify(compareDeterministic(read(args[2],"maps.jsonl"),args.slice(3,6).map(dir=>read(dir,"games.jsonl")),args.slice(6,9).map(dir=>read(dir,"games.jsonl")),args[1]),null,2));
else { console.error("Usage: node tools/audit_certified_map_league.mjs CERT_DIR COMPACT_DIR MEDIUM_DIR LARGE_DIR | --self-test | --compare-current SHA CERT_DIR OLD_COMPACT OLD_MEDIUM OLD_LARGE NEW_COMPACT NEW_MEDIUM NEW_LARGE"); process.exitCode=2; }
