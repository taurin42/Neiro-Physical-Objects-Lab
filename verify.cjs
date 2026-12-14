const fs=require('node:fs'),assert=require('node:assert/strict')
const root='mod/vehicles/'
let configs=0,vars=0,points=0,limits=0
for(const id of fs.readdirSync(root)){
 const dir=root+id+'/'
 const data=JSON.parse(fs.readFileSync(dir+id+'.jbeam'))
 assert.deepEqual(data[id].variables.slice(1).map(x=>x[0]),['$labMass','$labStrength'])
 for (const f of fs.readdirSync(dir).filter(x=>x.endsWith('.pc'))){
  const cfg=JSON.parse(fs.readFileSync(dir+f))
  assert.equal(cfg.model,id)
  const part=data[cfg.parts.ng_road_shape||id]
  assert(part && part.nodes && part.beams)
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
for(const k of ['treeStrength','treeMass','railStrength','railMass']){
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
  assert.equal(span.length,12);assert.equal(faces.length,8)
  assert(span.every(t=>t[2].breakGroup===key && t[2].beamStrength!=='FLT_MAX'))
  assert(faces.every(t=>t[3]?.breakGroup===key))
  assert.equal(p.beams.slice(1).filter(([a,b,o])=>b.startsWith('tie')&&o.breakGroup===key).length,8)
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
