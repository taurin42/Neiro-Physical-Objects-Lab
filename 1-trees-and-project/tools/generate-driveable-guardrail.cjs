const fs=require('node:fs'),path=require('node:path');
const id='neiro_guardrail',dir=path.join(__dirname, '..', 'generated', 'vehicles', id);
fs.mkdirSync(dir, {recursive: true});
const save=(name,data)=>fs.writeFileSync(path.join(dir,name),typeof data==='string'?data:JSON.stringify(data,null,2));
const nodes=[['id','posX','posY','posZ']],beams=[['id1:','id2:']],triangles=[['id1:','id2:','id3:']],flexbodies=[['mesh','[group]:','nonFlexMaterials']];
const pos=new Map(),edges=new Set(),meshes={};
function node(n,x,y,z,group,mass,fixed=false){nodes.push([n,x,y,z,{group,nodeWeight:mass,fixed,collision:!fixed,nodeMaterial:'|NM_METAL',selfCollision:false}]);pos.set(n,[x,y,z]);return n;}
function beam(a,b){const key=[a,b].sort().join('/');if(!edges.has(key)){edges.add(key);beams.push([a,b]);}}
function boxSection(r){for(let i=0;i<4;i++)for(let j=i+1;j<4;j++)beam(r[i],r[j]);}
function join(a,b){for(let i=0;i<4;i++)for(const j of [i,(i+1)%4,(i+3)%4])beam(a[i],b[j]);}
function sides(a,b){for(let i=0;i<4;i++){let j=(i+1)%4;triangles.push([a[i],b[i],b[j]],[a[i],b[j],a[j]]);}}
function section(name,group,mat,rows,caps=true){
 const faces=meshes[name]||[];if(!meshes[name])flexbodies.push([name,[group]]);
 for(let k=1;k<rows.length;k++)for(let i=0;i<rows[k].length;i++){let j=(i+1)%rows[k].length;faces.push([mat,rows[k-1][i],rows[k][i],rows[k][j]],[mat,rows[k-1][i],rows[k][j],rows[k-1][j]]);}
 if(caps)for(const r of [rows[0],rows.at(-1)])for(let i=1;i<r.length-1;i++)faces.push([mat,r[0],r[i],r[i+1]]);
 meshes[name]=faces;
}
const rail=[],metal='ng_guard_galvanized',postMat='ng_guard_post',reflector='ng_guard_reflector';
beams.push({beamSpring:1500000,beamDamp:135,beamDeform:21000,beamStrength:170000});
const profile=[[.10,.81],[.205,.77],[.215,.735],[.125,.657],[.215,.58],[.205,.54],[.10,.495]];
const cross=[...profile,...profile.toReversed().map(([x,z])=>[x-.008,z])];
const railRows=[];
for(let i=0;i<=16;i++){
 const y=(i-8)*.5;
 const ring=[[.095,.49],[.212,.49],[.212,.81],[.095,.81]].map(([x,z],j)=>node('r'+i+'_'+j,x,y,z,'rail',1.8));
 boxSection(ring);if(i){join(rail[i-1],ring);sides(rail[i-1],ring);}
 rail.push(ring);railRows.push(cross.map(([x,z])=>[x,y,z]));
}
section('ng_rail','rail',metal,railRows);
for(const i of [0,16]){const r=rail[i];triangles.push([r[0],r[1],r[2]],[r[0],r[2],r[3]]);}
for(let k=0;k<5;k++){
 const y=(k-2)*1.8,g='post'+k;
 const rect=[[-.10,-.065],[.035,-.065],[.035,.065],[-.10,.065]];
 function ring(z,tag,fixed){return rect.map(([x,dy],i)=>node(g+tag+i,x,y+dy,z,g,3.8,fixed));}
 const base=ring(.005,'b',true),waist=ring(.32,'w',false),top=ring(.73,'t',false);
 beams.push({beamSpring:1100000,beamDamp:160,beamDeform:15500,beamStrength:145000});
 boxSection(waist);boxSection(top);join(base,waist);join(waist,top);sides(base,waist);sides(waist,top);
 const shape=[[-.10,-.065],[.035,-.065],[.035,-.05],[-.085,-.05],[-.085,.05],[.035,.05],[.035,.065],[-.10,.065]];
 section('ng_'+g,g,postMat,[.005,.32,.73].map(z=>shape.map(([x,dy])=>[x,y+dy,z])));
 beams.push({beamSpring:750000,beamDamp:85,beamDeform:14500,beamStrength:48000});
 const nearest=rail[Math.round(y/.5)+8];for(let j=0;j<4;j++){beam(top[j],nearest[j]);beam(top[j],nearest[(j+1)%4]);}
 if(k%2===0){const patch=[[.219,.715],[.227,.715],[.227,.749],[.219,.749]];section('ng_mark'+k,'rail',reflector,[y-.055,y+.055].map(h=>patch.map(([x,z])=>[x,h,z])));}
}
const ref=[node('origin',0,0,.005,'anchor',1,true),node('back',0,.35,.005,'anchor',1,true),node('left',.20,0,.005,'anchor',1,true),node('up',0,0,.21,'anchor',1,true)];
for(const r of beams.slice(1).filter(Array.isArray))if(r.some(n=>!pos.has(n)))throw Error('Missing beam node');
save(id+'.jbeam',{[id]:{information:{authors:'Neiro',name:'Driveable Guardrail'},slotType:'main',controller:[['fileName'],['ngGuardDrive']],refNodes:[['ref:','back:','left:','up:'],ref],cameraExternal:{distance:9,distanceMin:2,offset:{x:0,y:0,z:.6}},nodes,beams,triangles,flexbodies}});
save('info.json',{Name:'Driveable Guardrail',Author:'Neiro',Type:'Prop',default_pc:'standard'});
save('standard.pc',{format:2,model:id,parts:{}});
save('info_standard.json',{Configuration:'8 m W-beam',Description:'Drive into position with throttle, reverse with brake, steer and release the controls to anchor.'});
const colors={[metal]:[.63,.66,.68],[postMat]:[.34,.38,.40],[reflector]:[1,.51,.075]};
save('main.materials.json',Object.fromEntries(Object.entries(colors).map(([m,c])=>[m,{name:m,mapTo:m,class:'Material',version:1.5,doubleSided:true,Stages:[{baseColorFactor:[...c,1],metallicFactor:m===reflector?.1:.72,roughnessFactor:m===reflector?.3:.48}]}])));
function geo([name,faces]){
 let verts=[],normals=[],mats={};
 for(const [mat,a,b,c] of faces){
 const u=b.map((x,i)=>x-a[i]),v=c.map((x,i)=>x-a[i]);const n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]],length=Math.hypot(...n);if(length<1e-10)continue;
 for(const p of [a,b,c]){(mats[mat]??=[]).push(verts.length/3);verts.push(...p);normals.push(...n.map(x=>x/length));}
 }
 const src=(k,vs)=>`<source id="${name}-${k}"><float_array id="${name}-${k}-a" count="${vs.length}">${vs.map(x=>+x.toFixed(5)).join(' ')}</float_array><technique_common><accessor source="#${name}-${k}-a" count="${vs.length/3}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>`;
 return `<geometry id="${name}-geo" name="${name}"><mesh>${src('pos',verts)}${src('nor',normals)}<vertices id="${name}-v"><input semantic="POSITION" source="#${name}-pos"/></vertices>${Object.entries(mats).map(([m,ix])=>`<triangles material="${m}" count="${ix.length/3}"><input semantic="VERTEX" offset="0" source="#${name}-v"/><input semantic="NORMAL" offset="0" source="#${name}-nor"/><p>${ix.join(' ')}</p></triangles>`).join('')}</mesh></geometry>`;
}
const mats=Object.keys(colors);
save('guardrail.dae',`<?xml version="1.0"?><COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1"><asset><created>2026-12-01T00:00:00Z</created><modified>2026-12-01T00:00:00Z</modified><unit meter="1" name="meter"/><up_axis>Z_UP</up_axis></asset><library_effects>${mats.map(m=>`<effect id="${m}-fx"><profile_COMMON><technique sid="common"><lambert><diffuse><color>${colors[m].join(' ')} 1</color></diffuse></lambert></technique></profile_COMMON></effect>`).join('')}</library_effects><library_materials>${mats.map(m=>`<material id="${m}" name="${m}"><instance_effect url="#${m}-fx"/></material>`).join('')}</library_materials><library_geometries>${Object.entries(meshes).map(geo).join('')}</library_geometries><library_visual_scenes><visual_scene id="Scene">${Object.keys(meshes).map(m=>`<node id="${m}" name="${m}"><instance_geometry url="#${m}-geo"><bind_material><technique_common>${mats.map(s=>`<instance_material symbol="${s}" target="#${s}"/>`).join('')}</technique_common></bind_material></instance_geometry></node>`).join('')}</visual_scene></library_visual_scenes><scene><instance_visual_scene url="#Scene"/></scene></COLLADA>`);
console.log(pos.size+' nodes, '+edges.size+' beams');
