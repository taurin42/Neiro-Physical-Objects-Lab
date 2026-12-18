const fs=require('node:fs'),assert=require('node:assert/strict')
const root='mod/vehicles/'
let configs=0,vars=0,points=0,limits=0

function verifyPole(dir, part) {
 const nodes=new Map(part.nodes.slice(1).map(row=>[row[0], row]))
 const anchored=new Set([...nodes].filter(([,row])=>row[4].fixed).map(([id])=>id))
 for(const anchor of ['anchor','anchorLeft','anchorBack','anchorUp']){
  assert(anchored.has(anchor) && !nodes.get(anchor)[4].collision,anchor)
 }
 const edges=part.beams.slice(1)
 const faces=part.triangles.slice(1)
 const flex=part.flexbodies.slice(1)
 const expectedBreak={neiro_sidewalk:'pole_breakaway',neiro_eca_utility:'pole_fracture',neiro_wood8:'pole_fracture'}[flex[0][0]]
 const mesh=fs.readFileSync(dir+'poles.dae','utf8')
 const yields=edges.filter(([, ,options])=>options.beamDeform!=='FLT_MAX')
 const breaks=edges.filter(([, ,options])=>options.beamStrength!=='FLT_MAX')
 function connected(start, beams) {
  const found=new Set(start)
  for(let previous=-1;found.size!==previous;){
   previous=found.size
   for(const [a,b] of beams){
    if(found.has(a))found.add(b)
    if(found.has(b))found.add(a)
   }
  }
  return found
 }
 assert.equal(connected(anchored,edges).size,nodes.size)
 if(expectedBreak){
  assert.equal(yields.length,0)
  assert.equal(breaks.length,39)
  assert(breaks.every(([, ,options])=>options.breakGroup===expectedBreak && options.disableMeshBreaking))
  assert(edges.every(([, ,options])=>!options.breakGroup || options.beamStrength!=='FLT_MAX'))
  const survivingEdges=edges.filter(([, ,options])=>options.breakGroup!==expectedBreak)
  const base=connected(anchored,survivingEdges)
  const [upperNode]=[...nodes].find(([,row])=>row[4].group==='pole')
  const free=connected([upperNode],survivingEdges)
  assert.equal(base.size+free.size,nodes.size)
  assert(breaks.every(([a,b])=>base.has(a)!==base.has(b)))
  assert.equal(flex.length,2)
  assert.deepEqual(flex.map(([,groups])=>groups),[['pole'],['pole_base']])
  for(const [id,row] of nodes){
   assert(base.has(id)!==free.has(id),id)
   if(row[4].group)assert.equal(base.has(id),row[4].group==='pole_base',id)
  }
  const join=faces.filter(([, , ,options])=>options?.breakGroup===expectedBreak)
  assert.equal(join.length,12)
  const capNodes=new Set(join.flatMap(face=>face.slice(0,3)))
  const caps=faces.filter(face=>!face[3] && face.every(id=>capNodes.has(id)))
  assert.equal(caps.filter(face=>face.every(id=>base.has(id))).length,4)
  assert.equal(caps.filter(face=>face.every(id=>free.has(id))).length,4)
  for(const [a,b,c,options] of faces){
   const crossings=new Set([a,b,c].map(id=>base.has(id)))
   assert.equal(options?.breakGroup,crossings.size===2?expectedBreak:undefined)
  }
  const seamVertices=[...capNodes].filter(id=>base.has(id)).map(id=>{
   const corner=id.split('_').at(-1)
   const upper=[...capNodes].find(other=>free.has(other) && other.endsWith('_'+corner))
   assert(upper,id)
   return nodes.get(id).slice(1,4).map((value,axis)=>(value+nodes.get(upper)[axis+1])/2)
  })
  for(const [name] of flex){
   const positions=mesh.match(new RegExp(`<float_array id="${name}p-arr"[^>]*>([^<]+)<`))
   assert(positions,name)
   const points=positions[1].trim().split(/\s+/).map(Number)
   const vertices=points.filter((_,index)=>index%3===0).map((_,index)=>points.slice(index*3,index*3+3))
   for(const point of seamVertices){
    assert(vertices.some(vertex=>vertex.every((value,axis)=>Math.abs(value-point[axis])<0.00005)),name)
   }
  }
 }else{
  assert.equal(breaks.length,0)
  assert.equal(flex.length,1)
  assert(yields.length>0 && yields.some(([a])=>anchored.has(a)))
  assert(yields.every(([a,b])=>[a,b].every(id=>nodes.get(id)[3]<0.6)))
  assert(faces.every(face=>!face[3]?.breakGroup))
 }
 const contact=new Set()
 for(const [a,b,c] of faces){
  const face=[a,b,c]
  assert.equal(new Set(face).size,3)
  assert(face.every(id=>nodes.has(id)))
  for(const id of face)contact.add(id)
 }
 for(const [id,row] of nodes){
  if(id.startsWith('brace'))assert(!row[4].collision && !row[4].group && !contact.has(id),id)
  else if(!anchored.has(id))assert(row[4].collision && contact.has(id),id)
 }
 for(const [name,groups] of flex){
  assert(mesh.includes('<node id="'+name+'"') && mesh.includes('<geometry id="'+name+'-geo"'),name)
  for(const group of groups)assert([...nodes.values()].some(row=>row[4].group===group),group)
 }
}

for(const id of fs.readdirSync(root)){
 const dir=root+id+'/'
 const data=JSON.parse(fs.readFileSync(dir+id+'.jbeam'))
 assert.deepEqual(data[id].variables.slice(1).map(x=>x[0]),['$labMass','$labStrength'])
 for (const f of fs.readdirSync(dir).filter(x=>x.endsWith('.pc'))){
  const cfg=JSON.parse(fs.readFileSync(dir+f))
  assert.equal(cfg.model,id)
  const selected=Object.entries(cfg.parts).find(([slot,part])=>data[part]?.slotType===slot && data[part].nodes)
  const part=data[selected?.[1]||id]
  assert(part && part.nodes && part.beams)
  if(id==='neiro_pole')verifyPole(dir,part)
  const names=new Set(part.nodes.slice(1).map(row=>row[0]))
  assert.equal(names.size,part.nodes.length-1)
  for(const node of part.nodes.slice(1)){
   assert.match(node[4].nodeWeight,/^\$=[0-9.]+ \* \$labMass \/ 100$/)
   points++
  }
  for(const beam of part.beams.slice(1)){
   if(Array.isArray(beam))assert(names.has(beam[0])&&names.has(beam[1]))
   const opts=Array.isArray(beam)?beam[2]:beam
   if(!opts)continue
   for(const k of ['beamDeform','beamStrength']){
    if(opts[k]!=null && opts[k]!=='FLT_MAX'){
     assert.match(opts[k],/^\$=[0-9.]+ \* \$labStrength \/ 100$/)
     limits++
    }
   }
  }
  configs++
 }
 vars+=2
}
const ui=fs.readFileSync('mod/ui/ui-vue/mods/neiroLab/LabSettings.vue','utf8')
const config=fs.readFileSync('mod/lua/common/neiroLab/catalog.lua','utf8')
for(const k of ['poleStrength','poleMass','treeStrength','treeMass','railStrength','railMass']){
 assert(ui.includes('"'+k+'"') && config.includes(k+'=100'))
}
console.log({configs,vars,points,limits})

const rails=root+'neiro_road_guardrail/'
const parts=JSON.parse(fs.readFileSync(rails+'neiro_road_guardrail.jbeam'))
const mesh=fs.readFileSync(rails+'road_guardrails.dae','utf8')
let strips=0
for(const [id,p] of Object.entries(parts)){
 if(!p.nodes)continue
 const n=new Map(p.nodes.slice(1).map(row=>[row[0],row[4]]))
 for(const [name,o] of n)if(name.startsWith('support') && o.collision){
  assert.equal(o.frictionCoef,0.12)
  assert.equal(o.slidingFrictionCoef,0.08)
 }
 for(const [name,groups] of p.flexbodies.slice(1)){
  assert(mesh.includes('<node id="'+name+'"') && mesh.includes('<geometry id="'+name+'-geo"'),name)
  for(const g of groups)assert([...n.values()].some(o=>o.group===g),g)
 }
 const fixed=new Set([...n].filter(([name,o])=>o.fixed && name.startsWith('support')).map(([name])=>name))
 const edges=[]
 for(const [a,b,o] of p.beams.slice(1)){
  if(a.startsWith('support'))assert(!o.breakGroup && o.beamStrength==='FLT_MAX')
  if(b.startsWith('tiepanel') && !o.breakGroup)
   assert.equal(o.beamDeform,/^ng_road_italy(_common|_concrete)?$/.test(id)?'$=14500 * $labStrength / 100':'$=6000 * $labStrength / 100',id+': '+b)
  if(!o.breakGroup)edges.push([a,b])
 }
 for(let last=-1;fixed.size!==last;){
  last=fixed.size
  for(const [a,b] of edges){
   if(fixed.has(a))fixed.add(b)
   if(fixed.has(b))fixed.add(a)
  }
 }
 for(const name of n.keys())if(name.startsWith('panel'))assert(fixed.has(name),id+': detached '+name)
 for(const [name] of p.flexbodies.slice(1)){
  const g=name.match(/_(panel\d)L$/)?.[1]
  if(!g)continue
  const key='tear_'+g
  const crosses=ids=>['L','R'].every(side=>ids.some(i=>n.get(i).group===g+side))
  const span=p.beams.slice(1).filter(t=>crosses(t.slice(0,2)))
  const faces=p.triangles.slice(1).filter(t=>crosses(t.slice(0,3)))
  assert(p.beams.slice(1).filter(t=>t[2].breakGroup===key).every(t=>t[2].disableMeshBreaking))
  for(const side of ['L','R']){
   const retained=p.triangles.slice(1).filter(t=>t.slice(0,3).every(i=>n.get(i).group===g+side))
   assert(retained.length>=16 && retained.every(t=>!t[3]?.breakGroup))
  }
  assert.equal(span.length,12);assert.equal(faces.length,8)
  assert(span.every(t=>t[2].breakGroup===key && t[2].beamStrength!=='FLT_MAX'))
  assert(faces.every(t=>t[3]?.breakGroup===key))
  const ties=p.beams.slice(1).filter(([a,b,o])=>b.startsWith('tie')&&o.breakGroup===key)
  assert.equal(ties.filter(t=>t[2].beamStrength!=='FLT_MAX').length,8)
  assert.equal(ties.length,[...n.values()].filter(o=>o.group===g+'L'||o.group===g+'R').length-8)
  strips++
 }
}
assert.equal(strips,16)
console.log({strips})

for(const part of ['italy','italy_common','italy_concrete']){
 const p=parts['ng_road_'+part]
 assert(p.nodes.some(n=>n[0].startsWith('support')&&n[4].fixed))
 assert(!p.nodes.some(n=>n[0].startsWith('support')&&n[4].collision))
 assert(!p.triangles.some(t=>t.some(n=>typeof n==='string'&&n.startsWith('support'))))
 assert(p.triangles.some(t=>t[0].startsWith('panel')))
}
