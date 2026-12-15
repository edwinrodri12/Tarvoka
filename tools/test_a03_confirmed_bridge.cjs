'use strict';
// Source integration audit. Actual SceneTree behavior requires Godot.
function audit(actions,map,terrain){
  const check=(condition,label)=>{if(!condition)throw Error(label)};
  const must=(source,items)=>items.forEach(x=>check(source.includes(x),'Missing '+x));
  must(actions,[
    'not bool(scene.get_meta("visual_only",false))',
    'tile is Dictionary and tile.get("seen",false)==true and tile.get("visible",false)==true',
    'actor.get_parent()!=scene or str(actor.name)!="Unidad3D_"+id',
    'not is_same(result.get("state"),current)',
    'result.get("consumed_unit_id","")!=(id if consumed else "")',
    'consumed and result["counter_damage"]!=0',
    'var hp: int=0 if participant==id and consumed else',
    'if not _expected_matches(expected,current):',
    'receipt.clear()',
    'not is_same(saved.get("after"),current)',
    'actor!=old["actor"]',
    'hp==0 and captured["kind"] in ["attack","attack_camp"]',
    'source.get("role")!="loitering" or not public_cell(scene,camp_cell)',
    'result.get("camp_pos")!=captured["target"] or result.get("camp_kind")!=camp["kind"]',
    'result.get("remaining_hp")!=remaining or result.get("destroyed")!=(remaining==0)',
    'if current.get("camps")!=camps:',
    'saved.get("expected_camps")!=null and current.get("camps")!=saved["expected_camps"]',
    'scene.remove_child(actor)',
    'kind not in ["move","impact"]',
    'public_cell(scene,origin) and public_cell(scene,cell)',
    'var public_origin:Variant=action.get("origin") if kind=="move" and start!=end else null',
    'not destination_public or (visibility_origin!=null and not public_cell(scene,visibility_origin))',
    'actor.name="EfectoRetiroA03_"+id',
    'Art.pose(actor,"destroy",0.0,4)',
    'prior.get("terrain")!=current.get("terrain") or not _defeated(prior,entry) or not _defeated(current,entry)',
    'scene.remove_child(actor)\n                actor.queue_free()',
    'const MAX_ACTIONS:int=4',
    'const MAX_WRECKS:int=2',
    'range(mini(_ambient.size(),8))'
  ]);
  check(!actions.includes('Session.attack(')&&!actions.includes('CombatActions.attack(')&&!actions.includes('Session.move('),'Driver may not execute authoritative actions');
  check(!actions.includes('["kind"]="attack"')&&!actions.includes('Art.pose(actor,"attack"'),'No generic reusable attack');
  const func=(src,name)=>{const i=src.indexOf('func '+name+'(');check(i>=0,'Function '+name);const j=src.indexOf('\nfunc ',i+1);return src.slice(i,j<0?src.length:j);};
  const player=func(map,'_confirm_3d_order');
  const ai=func(map,'_record_a03_ai_action');
  const sync=func(map,'sync_live_battle');
  const refresh=func(map,'_refresh_from_board');
  const before=(s,x,y)=>check(s.indexOf(x)>=0&&s.indexOf(y)>s.indexOf(x),'Incorrect sequencing: '+x+' / '+y);
  must(player,['A03Actions.capture','A03Actions.seal(a03_captured,event,_current_state())','a03_receipts.size()==1','A03Actions.consume(a03_receipts[0],after,before_scene)','_play_a03_effects(a03_effects)']);
  before(player,'A03Actions.capture','A03Actions.seal');
  before(player,'A03Actions.seal','A03Actions.consume');
  before(player,'A03Actions.consume','_play_a03_effects');
  must(ai,['_a03_ai_receipt.clear()','_m07_detailed_ai_active()','is_same(after,_current_state())','A03Actions.seal_ai(captured,event,after)','event.get("camp_visual_before")','_ai_last_action_observable','order["cell"]=result.get("camp_pos")']);
  must(sync,['A03Actions.consume_ai(_a03_ai_receipt,current,_scene,_m07_detailed_ai_active())','_play_a03_effects(a03_effects)']);
  must(func(map,'open_from_board'),['board.connect("tactical_action_committed",_record_a03_ai_action)']);
  must(func(map,'close_view'),['_disconnect_a03_ai_events()']);
  must(func(map,'open_from_state'),['_disconnect_a03_ai_events()']);
  must(refresh,['a03_controller.take_wrecks(_state_snapshot,_current_state())','_resume_a03_wrecks(carried_a03)']);
  must(func(map,'_play_a03_effects'),['is_same(effects.get("after"),_current_state())','actor.free()']);
  must(terrain,['if int(counters["units"].get("a03_visible",0))>0:','a03_actions.name=A03Actions.DRIVER','a03_rest_position']);
  return {status:'source_contract_pass',scope:'source assertions, not Godot',authoritative_action_calls:0,action_cap:4,retirement_cap:2,ambient_updates_per_cadence:8};
}
function selfTest(a,m,t){
 const cases=[
  [0,'not bool(scene.get_meta("visual_only",false))','false'],
  [0,'tile.get("visible",false)==true','true'],
  [0,'not is_same(result.get("state"),current)','false'],
  [0,'result.get("consumed_unit_id","")!=(id if consumed else "")','false'],
  [0,'receipt.clear()','pass'],
  [0,'actor!=old["actor"]','false'],
  [0,'kind not in ["move","impact"]','kind not in ["move","impact","attack"]'],
  [0,'not destination_public or (visibility_origin!=null and not public_cell(scene,visibility_origin))','false'],
  [1,'a03_receipts.size()==1','a03_receipts.size()>0'],
  [1,'A03Actions.seal_ai(captured,event,after)','{}'],
  [1,'board.connect("tactical_action_committed",_record_a03_ai_action)','pass'],
  [2,'a03_actions.name=A03Actions.DRIVER','pass'],
  [0,'not public_cell(scene,camp_cell)','false'],
  [0,'result.get("camp_pos")!=captured["target"] or result.get("camp_kind")!=camp["kind"]','false'],
  [0,'if current.get("camps")!=camps:','if false:'],
  [0,'saved.get("expected_camps")!=null and current.get("camps")!=saved["expected_camps"]','false'],
  [1,'event.get("camp_visual_before")','{}']
 ];
 for(const [i,from,to] of cases){const src=[a,m,t];if(!src[i].includes(from))throw Error('Missing mutation fixture '+from);src[i]=src[i].replace(from,to);let rejected=false;try{audit(...src)}catch(e){rejected=true}if(!rejected)throw Error('Accepted mutation '+from)}
 return cases.length;
}
if(require.main===module){const fs=require('node:fs'),path=require('node:path');const read=n=>fs.readFileSync(path.resolve(__dirname,'../scripts/ui/'+n+'.gd'),'utf8');const args=['A03BattleActionsV1','Battle3DMapView','BattleTerrain3D'].map(read);console.log(JSON.stringify({proof:audit(...args),rejected_mutations:selfTest(...args)},null,2));}
module.exports={audit,selfTest};
