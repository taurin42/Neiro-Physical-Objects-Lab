const fs = require('node:fs');
const path = require('node:path');
const profiles=[
 {id:'neiro_breakable_pine',name:'Breakable Pine',height:1,radius:1,spread:1,tiers:15,start:2.7,seed:307},
 {id:'neiro_young_fir',name:'Young Fir',height:.77,radius:.76,spread:.74,tiers:18,start:2.1,seed:59},
 {id:'neiro_forest_pine',name:'Forest Pine',height:1.28,radius:1.28,spread:1.32,tiers:11,start:3.85,seed:971},
];
profiles.push(
 {id:'neiro_aspen',name:'Roadside Aspen',height:1.04,radius:.8,spread:1.3,tiers:8,start:3,seed:101,family:'birch'},
 {id:'neiro_beech',name:'Spreading Beech',height:.94,radius:1.12,spread:1.75,tiers:9,start:2.6,seed:185,family:'beech'},
 {id:'neiro_leaf_bush',name:'Leafy Roadside Bush',height:1,radius:1,spread:1,tiers:0,start:0,seed:99,family:'beech',bush:true}
);
for(const profile of profiles){
const {id}=profile;
const meshName=key=>id+'_'+key;
const groupAt=k=>k<2?'stump':k<4?'lower':k<6?'middle':'timber';
const dir = path.join(__dirname, '..', 'generated', 'vehicles', id);
fs.mkdirSync(dir,{recursive:true});
const save=(name,data)=>fs.writeFileSync(path.join(dir,name),typeof data==='string'?data:JSON.stringify(data,null,2));
const nodes=[['id','posX','posY','posZ']], beams=[['id1:','id2:']], triangles=[['id1:','id2:','id3:']];
const ids=new Set(), edges=new Set();
function node(name,x,y,z,opts){ids.add(name);nodes.push([name,x,y,z,opts]);return name;}
function beam(a,b,opts){const k=[a,b].sort().join('/');if(edges.has(k))return; edges.add(k);beams.push(opts?[a,b,opts]:[a,b]);}
const tau=Math.PI*2;
const heights=[0,.17,.32,.76,1.35,2.05,2.85,3.7,4.6,5.5,6.35,7.1];
const radii=[.19,.155,.145,.14,.133,.124,.113,.102,.09,.077,.059,.034];
const wood={beamSpring:3600000,beamDamp:270,beamDeform:125000,beamStrength:'FLT_MAX'};
const ringNodeMass=[6,6,15,19,18,16,14,12,10,8,6,4];
// Longitudinal fibres carry bending load. Diagonals resist shear and yield first.
// Each link fractures independently so the far side can hinge under a glancing hit.
const fibres={beamType:'|ANISOTROPIC',beamSpring:3300000,beamDamp:320,springExpansion:4400000,dampExpansion:340,beamDeform:49000,beamStrength:76000,deformLimitExpansion:.008,beamLongBound:.16,disableMeshBreaking:true};
// Longer fibres bridge a torn cross-section. They fold in compression and
// progressively pull free on the opening side of the crack.
const bridgingFibres={beamType:'|ANISOTROPIC',beamSpring:8000,beamDamp:25,springExpansion:285000,dampExpansion:160,transitionZone:.025,beamDeform:'FLT_MAX',beamStrength:34000,disableMeshBreaking:true};
const shearLinks={beamSpring:2400000,beamDamp:230,beamDeform:26000,beamStrength:39000,disableMeshBreaking:true};
beams.push(wood);
const rings=heights.map((z,k)=>Array.from({length:4},(_,i)=>{
 const a=tau*i/4+Math.PI/4,r=radii[k];
 return node('r'+k+'_'+i,r*Math.cos(a),r*Math.sin(a),z,{group:groupAt(k),fixed:k<2,nodeWeight:ringNodeMass[k]*profile.radius**2*profile.height,nodeMaterial:'|NM_WOOD',frictionCoef:.85});
}));
for(let k=0;k<rings.length;k++){
 const ring=rings[k];
 for(let i=0;i<4;i++){
  const j=(i+1)%4;
  if(k>1){beam(ring[i],ring[j]);beam(ring[i],ring[(i+2)%4]);}
  if(!k)continue;
  const lower=rings[k-1];
  if(k===2)beam(rings[0][i],ring[i],{...bridgingFibres,beamLongBound:[.21,.27,.19,.24][i]});
  if(k>=2)for(const n of [i,j,(i+3)%4]){
      let joint;
   if([2,4,6].includes(k)){
    const template=n===i?fibres:shearLinks;
    const strength=profile.radius**2*({2:1,4:.76,6:.60})[k];
    joint={...template,beamDeform:template.beamDeform*strength,beamStrength:template.beamStrength*strength};
   }
   beam(lower[i],ring[n],joint);
  }
  if(k>=5 && groupAt(k-2)===groupAt(k))beam(rings[k-2][i],ring[(i+2)%4]);
  if(k!==2)triangles.push([lower[i],lower[j],ring[j]],[lower[i],ring[j],ring[i]]);
 }
}
for(const k of [1,2,3,4,5,6,11]){
 const r=rings[k],side=[2,4,6].includes(k)?[0,3,2,1]:[0,1,2,3];triangles.push([r[side[0]],r[side[1]],r[side[2]]],[r[side[0]],r[side[2]],r[side[3]]]);
}
const meshes={pine_stump:[],pine_lower:[],pine_middle:[],pine_crown:[]};
let seed=profile.seed;function rand(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;}
const bark='pine_bark',cut='pine_wood', greens=['pine_deep','pine_green','pine_tips'];
const face=(mesh,mat,...points)=>meshes[mesh].push({mat,points});
function tube(mesh, rows){
 const n=rows[0].length;
 for(let k=1;k<rows.length;k++)for(let i=0;i<n;i++){
  const j=(i+1)%n,a=rows[k-1],b=rows[k];face(mesh,bark,a[i],a[j],b[j]);face(mesh,bark,a[i],b[j],b[i]);
 }
 for(let i=1;i<n-1;i++){face(mesh,cut,rows[0][0],rows[0][i+1],rows[0][i]);face(mesh,cut,rows.at(-1)[0],rows.at(-1)[i],rows.at(-1)[i+1]);}
}
function circle(z,r,rough=false){return Array.from({length:12},(_,i)=>[r*Math.cos(tau*i/12),r*Math.sin(tau*i/12),z+(rough?.06*Math.sin(i*2.35):0)]);}
const fracture=circle(.245,.151).map(([x,y],i)=>[x,y,[.21,.31,.197,.264,.23,.303,.184,.271,.219,.29,.202,.256][i]]);
tube('pine_stump',[circle(0,.245),circle(.115,.17),fracture]);
const splitRing=(z,r)=>circle(z,r).map(([x,y,h],i)=>[x,y,h+.085*Math.sin(2.35*i)]);
const shoulder=splitRing(1.05,.137),fork=splitRing(2.45,.119);
tube('pine_lower',[fracture,circle(heights[2],radii[2]),circle(heights[3],radii[3]),shoulder]);
tube('pine_middle',[shoulder,circle(heights[4],radii[4]),circle(heights[5],radii[5]),fork]);
tube('pine_crown',[fork,...heights.slice(6).map((z,i)=>circle(z,radii[i+6])),circle(7.55,.012)]);
const branchOpts={beamSpring:48000,beamDamp:75,beamStrength:'FLT_MAX',beamDeform:5500};
for(let k=6;k<12;k+=2){
 const width=((7.8-heights[k])*.285+.15)*profile.spread/profile.radius;
 for(let i=0;i<4;i++){
  let a=i*tau/4+k*.67;
  let tip=node('b'+k+'_'+i,width*Math.cos(a),width*Math.sin(a),heights[k]+.11,{group:'timber',nodeWeight:1.4,nodeMaterial:'|NM_WOOD',frictionCoef:.65});
  for(const v of [...rings[k],rings[k===6?7:k-1][i]])beam(tip,v,branchOpts);
 }
}
// Layered sprays along radial boughs, with gaps between the whorls.
for(let level=0;level<profile.tiers;level++){
 let z=profile.start+level*(7.43-profile.start)/(profile.tiers-1), width=((7.8-z)*.30+.14)*profile.spread/profile.radius;
 if(profile.family)width=(.48+1.15*Math.sin(Math.PI*(level+.7)/(profile.tiers+.3)))*profile.spread/profile.radius;
 for(let i=0;i<(profile.family?7:9);i++){
  let a=tau*(i+rand()*.4)/9+level*2.4, len=width*(.76+rand()*.37);
  function p(t,s,h){return [len*t*Math.cos(a)-s*Math.sin(a),len*t*Math.sin(a)+s*Math.cos(a),z+(profile.family?.43*t*t:-.22*Math.sin(Math.PI*t)+.16*t)+h];}
  let end=p(1,0,0);
  face('pine_crown',bark,p(0,-.042,0),end,p(0,.042,0));
  // Each branch carries a pair of bent, alpha-cut foliage cards.
  for(const sign of [-1,1]){
   const w=sign*len*.32;
   const corners=[p(.04,0,.04),p(.84,w,.13),p(1.06,w*.18,.20),p(.20,-w*.18,.02)];
   const uv=[[0,0],[1,0],[1,1],[0,1]];
   for(const indices of [[0,1,2],[0,2,3]]){
    meshes.pine_crown.push({mat:greens[(level+i)%3],points:indices.map(n=>corners[n]),uv:indices.map(n=>uv[n])});
   }
  }
 }
}
if(profile.bush){
 for(const key of Object.keys(meshes))delete meshes[key];
 meshes.bush=[];
 for(let arm=0;arm<11;arm++){
  const a=arm*tau/11,dx=Math.cos(a),dy=Math.sin(a);
  const reach=.65+.5*rand(),height=.65+.65*rand();
  const stem=(t,off,h)=>[dx*t*reach-dy*off,dy*t*reach+dx*off,t*height+h];
  face('bush',bark,stem(0,-.035,0),stem(.95,0,0),stem(0,.035,0));
  for(let k=0;k<4;k++){
   const t=.28+k*.17,w=.26+.12*rand();
   const quad=[stem(t,-w,-.12),stem(t,w,-.12),stem(t+.27,w*.8,.22),stem(t+.27,-w*.8,.22)];
   for(const ix of [[0,1,2],[0,2,3]])meshes.bush.push({mat:greens[k%3],points:ix.map(i=>quad[i]),uv:ix.map(i=>[[0,0],[1,0],[1,1],[0,1]][i])});
  }
 }
}
for(const row of nodes.slice(1)){row[1]*=profile.radius;row[2]*=profile.radius;row[3]*=profile.height;}
const scaled=new Set();
for(const faces of Object.values(meshes))for(const face of faces)for(const p of face.points){
 if(!scaled.has(p)){p[0]*=profile.radius;p[1]*=profile.radius;p[2]*=profile.height;scaled.add(p);}
}
const palette={pine_bark:[.25,.155,.09],pine_wood:[.72,.52,.32],pine_deep:[.064,.19,.106],pine_green:[.095,.26,.14],pine_tips:[.16,.33,.18]};
const firPath='/assets/materials/tree/fir/';
const mats={};
for(const [m,c] of Object.entries(palette)){
 const leaf=greens.includes(m), texture=leaf?'t_fir_leaves':'t_fir_bark';
  let base=firPath+texture+'/'+texture;
 if(profile.family==='birch')base='/assets/materials/tree/birch/'+(leaf?'t_birch_leaves/t_birch_leaves':'t_birch_bark/t_birch_bark');
 if(profile.family==='beech')base='/assets/materials/tree/beech/'+(leaf?'t_beech_leaves/t_beech_leaves':'t_beech_trunk/t_beech_bark');
 const stage=m===cut?{baseColorFactor:[...c,1]}:{baseColorMap:base+'_b.color.dds',normalMap:base+'_nm.normal.dds',roughnessMap:base+'_r.data.dds'};
 if(leaf)stage.opacityMap=base+'_o.data.dds';
 mats[meshName(m)]={name:meshName(m),mapTo:meshName(m),class:'Material',version:1.5,doubleSided:true,alphaTest:leaf,alphaRef:75,Stages:[stage]};
}
save('main.materials.json',mats);
function geometry([name,faces]){
 let verts=[],normals=[],tex=[],byMat={};
 for(const {points,mat,uv} of faces){
  let [a,b,c]=points,u=b.map((v,i)=>v-a[i]),v=c.map((n,i)=>n-a[i]);
  let n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]],mag=Math.hypot(...n);
  if(!mag)throw Error('Degenerate face');n=n.map(x=>x/mag);
  const angles=points.map(p=>Math.atan2(p[1],p[0])/tau); const seam=Math.max(...angles)-Math.min(...angles)>.5; for(const [i,p] of points.entries()){tex.push(...(uv?.[i]??[angles[i]+(seam&&angles[i]<0?1:0),p[2]/1.05]));(byMat[mat]??=[]).push(verts.length/3);verts.push(...p);normals.push(...n);}
 }
 function source(key,values,axes=["X","Y","Z"]){return '<source id="'+key+'"><float_array id="'+key+'-a" count="'+values.length+'">'+values.map(x=>+x.toFixed(6)).join(' ')+'</float_array><technique_common><accessor source="#'+key+'-a" count="'+values.length/axes.length+'" stride="'+axes.length+'">'+axes.map(x=>'<param name="'+x+'" type="float"/>').join('')+'</accessor></technique_common></source>';}
 return '<geometry id="'+name+'-geo" name="'+name+'"><mesh>'+source(name+'-p',verts)+source(name+'-n',normals)+source(name+'-uv',tex,['S','T'])+'<vertices id="'+name+'-v"><input semantic="POSITION" source="#'+name+'-p"/></vertices>'+Object.entries(byMat).map(([m,ix])=>'<triangles material="'+m+'" count="'+ix.length/3+'"><input semantic="VERTEX" offset="0" source="#'+name+'-v"/><input semantic="NORMAL" offset="0" source="#'+name+'-n"/><input semantic="TEXCOORD" source="#'+name+'-uv" offset="0" set="0"/><p>'+ix.join(' ')+'</p></triangles>').join('')+'</mesh></geometry>';
}
const materials=Object.keys(palette), parts=Object.keys(meshes).map(meshName);
save('pine.dae','<?xml version="1.0"?><COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1"><asset><created>2026-11-30T00:00:00Z</created><modified>2026-11-30T00:00:00Z</modified><unit name="meter" meter="1"/><up_axis>Z_UP</up_axis></asset><library_effects>'+materials.map(m=>'<effect id="'+m+'-fx"><profile_COMMON><technique sid="common"><lambert><diffuse><color>'+palette[m].join(' ')+' 1</color></diffuse></lambert></technique></profile_COMMON></effect>').join('')+'</library_effects><library_materials>'+materials.map(m=>'<material id="'+m+'" name="'+meshName(m)+'"><instance_effect url="#'+m+'-fx"/></material>').join('')+'</library_materials><library_geometries>'+Object.entries(meshes).map(([k,v])=>geometry([meshName(k),v])).join('')+'</library_geometries><library_visual_scenes><visual_scene id="Scene">'+parts.map(m=>'<node id="'+m+'" name="'+m+'"><instance_geometry url="#'+m+'-geo"><bind_material><technique_common>'+materials.map(s=>'<instance_material symbol="'+s+'" target="#'+s+'"/>').join('')+'</technique_common></bind_material></instance_geometry></node>').join('')+'</visual_scene></library_visual_scenes><scene><instance_visual_scene url="#Scene"/></scene></COLLADA>');
// Use the moving trunk for the camera reference after fracture.
const refs=[rings[2][2],rings[2][1],rings[2][3],rings[3][2]];
save(id+'.jbeam',{[id]:{information:{name:profile.name,authors:'Neiro'},slotType:'main',refNodes:[['ref:','back:','left:','up:'],refs],cameraExternal:{distance:12,distanceMin:2,offset:{x:0,y:0,z:3}},flexbodies:[['mesh','[group]:','nonFlexMaterials'],...[['pine_stump','stump'],['pine_lower','lower'],['pine_middle','middle'],['pine_crown','timber']].map(([m,g])=>[meshName(m),[g]])],nodes,beams,triangles}});
save('info.json',{Name:profile.name,Type:'Prop',Author:'Neiro',default_pc:'standard'});
save('standard.pc',{format:2,model:id,parts:{}});
save('info_standard.json',{Configuration:profile.name,Description:profile.bush?'Flexible rooted shrub.':'Rooted tree with three fracture zones.'});
for(const rows of [beams,triangles])for(const row of rows.slice(1).filter(Array.isArray))for(const x of row.filter(v=>typeof v==='string'))if(!ids.has(x))throw Error(x);
for(const row of beams.slice(1).filter(Array.isArray)){
 const moving=n=>!rings.slice(0,2).flat().includes(n);
 if(moving(row[0])!==moving(row[1])&&(!Number.isFinite(row[2]?.beamStrength)||row[2].breakGroup))throw Error('Invalid fracture link');
}
for(const k of [2,4,6]){
 const height=heights[k]*profile.height;
 const above=new Set(nodes.slice(1).filter(row=>row[3]>=height).map(row=>row[0]));
 for(const row of beams.slice(1).filter(Array.isArray)){
  if(above.has(row[0])!==above.has(row[1]) && !Number.isFinite(row[2]?.beamStrength))throw Error('Rigid path through fracture '+k);
 }
}
if(profile.bush){
 const n=[nodes[0]],b=[beams[0],{beamSpring:6500,beamDamp:38,beamDeform:2200,beamStrength:'FLT_MAX'}],t=[triangles[0]];
 for(let level=0;level<3;level++)for(let i=0;i<4;i++){
  const a=tau*i/4,r=[.17,.54,.85][level];
  n.push(['s'+level+i,r*Math.cos(a),r*Math.sin(a),[.02,.52,.98][level],{group:'shrub',nodeWeight:1.6,fixed:level===0,nodeMaterial:'|NM_WOOD',frictionCoef:.35}]);
  if(!level)continue;
  const j=(i+1)%4;
  for(const k of [i,j,(i+3)%4])b.push(['s'+(level-1)+k,'s'+level+i]);
  b.push(['s'+level+i,'s'+level+j]);
  t.push(['s'+(level-1)+i,'s'+(level-1)+j,'s'+level+i]);
 }
 b.push(['s20','s22'],['s21','s23']);
 save(id+'.jbeam',{[id]:{information:{name:profile.name,authors:'Neiro'},slotType:'main',refNodes:[['ref:','back:','left:','up:'],['s02','s01','s00','s12']],nodes:n,beams:b,triangles:t,flexbodies:[['mesh','[group]:','nonFlexMaterials'],[meshName('bush'),['shrub']]]}});
}
console.log(profile.name);
}


