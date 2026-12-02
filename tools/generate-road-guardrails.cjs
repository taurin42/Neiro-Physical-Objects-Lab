const fs = require('node:fs');
const path = require('node:path');
const id = 'neiro_road_guardrail';
const dir = path.join(__dirname, '..', 'generated', 'vehicles', id);
fs.mkdirSync(dir, {recursive: true});
function save(name, value) {
  fs.writeFileSync(path.join(dir, name), typeof value === 'string' ? value : JSON.stringify(value, null, 2));
}

const materials = {
  steel: [0.57, 0.60, 0.61], zinc: [0.43, 0.46, 0.47], bolt: [0.32, 0.34, 0.35],
  red: [0.62, 0.055, 0.036], blue: [0.04, 0.17, 0.52], white: [0.88, 0.86, 0.80],
  reflector: [0.71, 0.10, 0.04], concrete: [0.49, 0.47, 0.43],
};
const matName = name => 'ng_road_' + name;
const meshData = {};
const jbeam = {
  [id]: {
    information: {authors: 'Neiro', name: 'Deformable Road Guardrails'},
    slotType: 'main',
    slots: [['type', 'default', 'description'], ['ng_road_shape', 'ng_road_w1', 'Guardrail section']],
    refNodes: [['ref:', 'back:', 'left:', 'up:'], ['anchor', 'anchorBack', 'anchorLeft', 'anchorUp']],
    cameraExternal: {distance: 4, distanceMin: 1.5, offset: {x: 0, y: 0, z: 0.2}},
  },
};

const rail = {beamSpring: 920000, beamDamp: 120, beamDeform: 11500, beamStrength: 83000};
const post = {beamSpring: 820000, beamDamp: 125, beamDeform: 9000, beamStrength: 57000};
const mount = {beamSpring: 540000, beamDamp: 86, beamDeform: 6300, beamStrength: 23000};
const corrugation = [[.029,-.156],[.011,-.145],[-.016,-.124],[-.044,-.101],[-.048,-.079],
  [-.030,-.056],[-.005,-.037],[.012,-.015],[.013,.014],[-.005,.035],
  [-.031,.057],[-.047,.080],[-.043,.104],[-.016,.125],[.012,.145],[.030,.156]];

const profiles = [];
for (const [key, width] of [['w1', 2], ['w2', 2.035]]) {
  for (const colour of ['steel','blue','red','white']) {
    profiles.push({key: key + (colour === 'steel' ? '' : '_' + colour), label: 'W-beam ' + width + ' m', width, colour});
  }
}
profiles.push(
  {key:'post',label:'Galvanized roadside post',upright:[0,1.10,.10,.15], tab:.15},
  {key:'post_ec',label:'Roadside post with reflector',upright:[0,1.10,.10,.17], tab:.28},
  {key:'post_hr',label:'Deep-set roadside post',upright:[-1.10,1.10,.10,.17], tab:.28},
  {key:'post_support',label:'Long support post',upright:[-.81,.70,.11,.08], offset:[.02,.07]},
  {key:'post_automation',label:'High roadside post',upright:[0,1.55,.08,.14]},
  {key:'post_automation2',label:'Offset roadside post',upright:[-.51,.70,.15,.15],tab:.23},
  {key:'endpost',label:'Safety terminal post',upright:[-.19,1.38,.34,.36],tab:.19},
  {key:'end_l',label:'Flared left terminal',curve:[[.03,0],[-.12,0],[-.32,.06],[-.52,.17],[-.59,.28],[-.62,.35]]},
  {key:'end_r',label:'Flared right terminal',curve:[[-.03,0],[.12,0],[.32,.06],[.52,.17],[.59,.28],[.62,.35]]},
  {key:'end_city',label:'Curved road terminal',curve:[[-.42,-.07],[-.22,-.07],[.01,-.14],[.24,-.14],[.38,-.04],[.37,.11],[.25,.23]]},
  {key:'end_box',label:'Impact terminal',curve:[[0,-.045],[.36,-.045],[.77,-.085],[1.20,-.13],[1.65,-.17],[2.0,-.17]],
    height:-.14, terminalBox:true},
  {key:'italy',label:'Steel roadside section 3 m',width:3,height:.75,posts:[[-.77,.10],[.77,.10]],ground:-.77},
  {key:'italy_concrete',label:'Roadside section 3 m with a base',width:3,height:.75,posts:[[-.77,.10],[.77,.10]],ground:-.77,feet:true},
  {key:'italy_common',label:'Double wave steel section 3.1 m',width:3.1,height:.68,waveHeight:1.39,posts:[[-1.40,.065],[1.40,.065]],ground:-1.15},
  {key:'italy_end_l',label:'Roadside left terminal',curve:[[.01,0],[.12,0],[.25,.035],[.34,.09],[.39,.14]],height:.75,posts:[[.09,.10]],ground:-.77},
  {key:'italy_end_r',label:'Roadside right terminal',curve:[[-.01,0],[-.12,0],[-.25,.035],[-.34,.09],[-.39,.14]],height:.75,posts:[[-.09,.10]],ground:-.77},
  {key:'italy_common_end',label:'Double wave terminal',curve:[[-.25,-.16],[-.07,-.12],[-.045,0],[-.07,.12],[-.25,.16]],
    height:.675,waveHeight:1.39,posts:[[-.13,.05]],ground:-1.15},
  {key:'bridge',label:'Bridge guardrail 2 m',width:2.06, xOffset:-.07,height:.64,posts:[[-.91,.06],[.86,.06]],ground:0, lower:true},
  {key:'bridge_heavy',label:'Heavy bridge guardrail 3.1 m',width:3.10,height:.65,posts:[[-1.36,-.08],[1.36,-.08]],ground:-.1,lower:true, upper:true},
);

function generate(profile) {
  const {key} = profile;
  const partName = 'ng_road_' + key;
  const nodes = [['id','posX','posY','posZ']];
  const beams = [['id1:','id2:']];
  const triangles = [['id1:','id2:','id3:']];
  const flexbodies = [['mesh','[group]:','nonFlexMaterials']];
  const points = new Map(), connections = new Set();

  function node(name, p, group, mass, fixed = false, collidable = !fixed) {
    if (points.has(name)) throw new Error('Duplicate node ' + name);
    points.set(name, p);
    nodes.push([name, ...p, {group, nodeWeight:mass, fixed, collision:collidable, selfCollision:false, nodeMaterial:'|NM_METAL'}]);
    return name;
  }
  function link(a, b, properties) {
    const pair = [a,b].sort().join('/');
    if (!points.has(a) || !points.has(b) || a === b) throw new Error('Invalid link ' + pair);
    if (!connections.has(pair)) {
      connections.add(pair);
      beams.push([a,b,properties]);
    }
  }
  function brace(row, properties) {
    for (let i=0; i<row.length; i++) for (let j=i+1; j<row.length; j++) link(row[i],row[j],properties);
  }
  function join(a,b,properties,collision) {
    for (let i=0; i<4; i++) {
      const j = (i+1)%4;
      link(a[i],b[i],properties);
      link(a[i],b[j],properties);
      link(a[j],b[i],properties);
      if (collision) triangles.push([a[i],b[j],b[i]], [a[i],a[j],b[j]]);
    }
  }
  function shell(mesh, group, mat, rows, caps = false) {
    const name = partName + '_' + mesh;
    const faces = meshData[name] ??= [];
    if (!faces.length) flexbodies.push([name,[group]]);
    for (let row=1; row<rows.length; row++) {
      const a=rows[row-1], b=rows[row];
      for (let i=0; i<a.length; i++) {
        const j=(i+1)%a.length;
        faces.push([mat,a[i],b[j],b[i]],[mat,a[i],a[j],b[j]]);
      }
    }
    if (caps) {
      for (const [row,reverse] of [[rows[0],true],[rows.at(-1),false]]) {
        for (let i=1; i<row.length-1; i++) faces.push(reverse ? [mat,row[0],row[i],row[i+1]] : [mat,row[0],row[i+1],row[i]]);
      }
    }
  }
  function cuboid(mesh, group, mat, [x,y,z], [width,depth,height]) {
    const rect=[[-1,-1],[1,-1],[1,1],[-1,1]];
    shell(mesh, group, mat, [-1,1].map(s => rect.map(([a,b]) => [x+a*width/2,y+b*depth/2,z+s*height/2])), true);
  }
  function bolt(mesh, group, [x,y,z]) {
    const vertices=Array.from({length:6}, (_, i) => [x+Math.cos(i*Math.PI/3)*.011, z+Math.sin(i*Math.PI/3)*.011]);
    shell(mesh,group,'bolt',[y,y-.009].map(depth=>vertices.map(([px,pz])=>[px,depth,pz])),true);
  }
  function upright(n, x, y, bottom, top, width, depth, isVisible) {
    const group = 'support' + n;
    const rect = [[-1,-1],[1,-1],[1,1],[-1,1]];
    const physical = [bottom,bottom+(top-bottom)*.16,bottom+(top-bottom)*.59,top].map((z,i) =>
      rect.map(([a,b],j) => node(group+i+'_'+j,[x+a*width/2,y+b*depth/2,z],group,2.4,i===0,isVisible && i>=2)));
    for (const row of physical) brace(row,post);
    for (let i=1; i<physical.length; i++) {
      const properties = i === 1 ? {...post,beamDeform:7100,beamStrength:34500,breakGroup:group+'Base'} : post;
      join(physical[i-1],physical[i],properties,isVisible);
    }
    if (isVisible) {
      const w=width/2,d=depth/2,t=.013;
      const channel = [[-w,-d],[w,-d],[w,-d+t],[-w+t,-d+t],[-w+t,d-t],[w,d-t],[w,d],[-w,d]];
      shell(group,group,'zinc',[bottom,top].map(z=>channel.map(([a,b])=>[x+a,y+b,z])),false);
      cuboid(group+'Cap',group,'steel',[x,y,top-.009],[width+.012,depth+.012,.018]);
      if (profile.tab) {
        cuboid(group+'Arm',group,'steel',[x,y-profile.tab/2,top-.145],[width*.74,profile.tab,.045]);
        cuboid(group+'Marker',group,'reflector',[x,y-profile.tab,top-.142],[width*.55,.014,.028]);
      }
    }
    return physical.at(-1);
  }
  function strip(n, route, height, heightFactor=1, colour='steel', boxed=false) {
    const group = 'panel' + n;
    const rows = [], visible = [], wscale = heightFactor;
    for (const [i,[x,y]] of route.entries()) {
      // The W-profile faces the driving lane, on the local -Y side.
      const prev=route[Math.max(i-1,0)], next=route[Math.min(i+1,route.length-1)];
      const dx=next[0]-prev[0], dy=next[1]-prev[1], length=Math.hypot(dx,dy);
      const sign = route[0][0] > route.at(-1)[0] ? -1 : 1;
      const at = (depth,z, inset=0) => [x-sign*dy/length*depth+dx/length*inset,y+sign*dx/length*depth+dy/length*inset,height+z*wscale];
      const thickness = boxed ? .052 : .043;
      const half = boxed ? .075 : .151;
      const corners = [[-thickness,-half],[thickness,-half],[thickness,half],[-thickness,half]];
      const inset = profile.width && (i === 0 || i === route.length - 1) ? (i === 0 ? .032 : -.032) : 0;
      const ring=corners.map(([a,b],j)=>node(group+i+'_'+j,at(a,b,inset),group,1.55));
      brace(ring,rail);
      if (i) join(rows.at(-1),ring,rail,true);
      rows.push(ring);
      visible.push((boxed ? corners : [...corrugation,...[...corrugation].reverse().map(([d,z])=>[d+.006,z])]).map(([a,b])=>at(a,b)));
    }
    const first=rows[0], last=rows.at(-1);
    triangles.push([first[0],first[2],first[1]],[first[0],first[3],first[2]],
      [last[0],last[1],last[2]],[last[0],last[2],last[3]]);
    shell(group,group,colour,visible,true);
    return rows;
  }
  function attach(panel, slot, support, label) {
    const joints = panel[slot];
    const properties = {...mount, breakGroup:label};
    for (let i=0; i<4; i++) {
      link(support[i],joints[i],properties);
      link(support[i],joints[(i+1)%4],properties);
    }
  }

  node('anchor',[0,0,0],'anchor',1,true);
  node('anchorBack',[0,.36,0],'anchor',1,true);
  node('anchorLeft',[.22,0,0],'anchor',1,true);
  node('anchorUp',[0,0,.29],'anchor',1,true);

  if (profile.upright) {
    const [bottom,top,width,depth] = profile.upright;
    const [x,y] = profile.offset || [0,0];
    upright(0,x,y,bottom,top,width,depth,true);
  } else {
    const height=profile.height ?? 0;
    const width=profile.width ?? 1;
    const route = profile.curve ? [...profile.curve] : Array.from({length:Math.ceil(width/.37)+1},(_,i) =>
      [(profile.xOffset || 0)-width/2+i*width/Math.ceil(width/.37),0]);
    const anchorPoint = profile.curve && profile.curve[1];
    if (route[0][0] > route.at(-1)[0]) route.reverse();
    const panel = strip(0,route,height,profile.waveHeight,profile.colour);
    const lower = profile.lower && strip(1,route,height-.35,1,'zinc',true);
    const upper = profile.upper && strip(2,route,height+.45,.60,'steel',true);
    const posts = profile.posts || (profile.curve ? [[anchorPoint[0],anchorPoint[1]+.085]] : [[-width*.36,.11],[width*.36,.11]]);
    for (const [i,[x,y]] of posts.entries()) {
      const depth = .145;
      const top = profile.upper ? height+.49 : height+.155;
      const ground = profile.ground ?? height-.78;
      const supportingNodes=upright(i,x,y,ground,top,.09,depth,Boolean(profile.posts));
      const slot = route.reduce((best,p,j) => Math.abs(p[0]-x)<Math.abs(route[best][0]-x)?j:best,0);
      attach(panel,slot,supportingNodes,'railMount'+i);
      if (lower) attach(lower,slot,supportingNodes,'lowerMount'+i);
      if (upper) attach(upper,slot,supportingNodes,'upperMount'+i);
      if (profile.feet) cuboid('foot'+i,'support'+i,'concrete',[x,y,-.33],[.22,.24,.31]);
      if (!profile.curve) {
        for (const z of [-.118,.118]) bolt('bolt'+i+String(z),'panel0',[x,.007,height+z]);
      }
    }
    if (profile.terminalBox) cuboid('terminal','panel0','zinc',[2.00,-.045,-.16],[.19,.40,.48]);
  }
  jbeam[partName] = {
    information:{name:profile.label}, slotType:'ng_road_shape', nodes, beams, triangles, flexbodies,
  };
  if (key !== 'w1') save(key+'.pc',{format:2,model:id,parts:{ng_road_shape:partName}});
}
for (const profile of profiles) generate(profile);

save(id+'.jbeam',jbeam);
save('standard.pc',{format:2,model:id,parts:{ng_road_shape:'ng_road_w1'}});
save('info.json',{Name:'Deformable Road Guardrails',Author:'Neiro',Type:'Prop',default_pc:'standard'});
save('info_standard.json',{Configuration:'Galvanized W-beam, 2 m',Description:'Traffic barrier with bendable steel and breakable mounts.'});
save('main.materials.json',Object.fromEntries(Object.entries(materials).map(([m,c])=>[matName(m),
  {name:matName(m),mapTo:matName(m),class:'Material',version:1.5,doubleSided:true,
    Stages:[{baseColorFactor:[...c,1],metallicFactor:m==='concrete'?.03:.59,roughnessFactor:m==='concrete'?.84:.43}]}])));

function geometry(name,faces) {
  const vertices=[], normals=[], byMaterial={};
  for (const [mat,a,b,c] of faces) {
    const u=b.map((x,i)=>x-a[i]),v=c.map((x,i)=>x-a[i]);
    const n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]];
    const len=Math.hypot(...n);
    if (len<1e-10) continue;
    for (const p of [a,b,c]) {
      (byMaterial[mat]??=[]).push(vertices.length/3);
      vertices.push(...p);
      normals.push(...n.map(x=>x/len));
    }
  }
  function source(k,vs) {
    return `<source id="${name}-${k}"><float_array id="${name}-${k}-a" count="${vs.length}">${vs.map(x=>+x.toFixed(5)).join(' ')}</float_array><technique_common><accessor source="#${name}-${k}-a" count="${vs.length/3}" stride="3"><param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/></accessor></technique_common></source>`;
  }
  const triangles=Object.entries(byMaterial).map(([m,inds])=>`<triangles material="${m}" count="${inds.length/3}"><input semantic="VERTEX" offset="0" source="#${name}-v"/><input semantic="NORMAL" offset="0" source="#${name}-n"/><p>${inds.join(' ')}</p></triangles>`).join('');
  return `<geometry id="${name}-geo" name="${name}"><mesh>${source('p',vertices)}${source('n',normals)}<vertices id="${name}-v"><input semantic="POSITION" source="#${name}-p"/></vertices>${triangles}</mesh></geometry>`;
}
const mats=Object.keys(materials);
const effects=mats.map(m=>`<effect id="${m}-fx"><profile_COMMON><technique sid="common"><lambert><diffuse><color>${materials[m].join(' ')} 1</color></diffuse></lambert></technique></profile_COMMON></effect>`).join('');
const uses=mats.map(m=>`<material id="${m}" name="${matName(m)}"><instance_effect url="#${m}-fx"/></material>`).join('');
const meshEntries=Object.entries(meshData);
const instances=meshEntries.map(([m])=>`<node id="${m}" name="${m}"><instance_geometry url="#${m}-geo"><bind_material><technique_common>${mats.map(s=>`<instance_material symbol="${s}" target="#${s}"/>`).join('')}</technique_common></bind_material></instance_geometry></node>`).join('');
save('road_guardrails.dae',`<?xml version="1.0"?><COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1"><asset><created>2026-12-02T00:00:00Z</created><modified>2026-12-02T00:00:00Z</modified><unit meter="1" name="meter"/><up_axis>Z_UP</up_axis></asset><library_effects>${effects}</library_effects><library_materials>${uses}</library_materials><library_geometries>${meshEntries.map(([name,faces])=>geometry(name,faces)).join('')}</library_geometries><library_visual_scenes><visual_scene id="Scene">${instances}</visual_scene></library_visual_scenes><scene><instance_visual_scene url="#Scene"/></scene></COLLADA>`);
console.log(`${profiles.length} configs, ${meshEntries.length} generated meshes`);
