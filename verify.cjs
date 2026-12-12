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
