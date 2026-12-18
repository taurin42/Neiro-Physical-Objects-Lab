<template>
  <div class="lab">
    <div class="heading"><h2>Physical Objects Lab</h2><strong>0.2.0.10 β</strong></div>
    <p v-if="!draft">{{ message || "Загрузка…" }}</p>
    <template v-else>
      <p>100% — исходные параметры модели. У деревьев прочность влияет на изгиб и разрыв. У отбойников прочность задаёт порог смятия и разрыва ленты. Крепления остаются целыми. У столбов прочность влияет на изгиб, отрыв фонаря или перелом деревянной опоры. Вес меняет массу деталей.</p>
      <section v-for="group in groups" :key="group.key">
        <h3>{{ group.label }}</h3>
        <BngSwitch v-for="entry in group.toggles" :key="entry[0]" v-model="draft[entry[0]]" :disabled="saving">{{ entry[1] }}</BngSwitch>
        <div v-for="item in group.controls" :key="item[0]" class="control">
          <span>{{ item[1] }}</span><strong>{{ draft[item[0]] }}{{ item[5] }}</strong>
          <BngSlider v-model="draft[item[0]]" :min="item[2]" :max="item[3]" :step="item[4]" :disabled="saving" />
        </div>
      </section>
      <p>На плотных участках мод использует дополнительные модели сверх базового запаса. Их количество рассчитывается при загрузке карты.</p>
      <details>
        <summary>Имена дополнительных моделей</summary>
        <p>Через запятую. Указывай только одиночные деревья и двухметровые секции.</p>
        <BngInput v-model="draft.extraTrees" :disabled="saving" :maxlength="512" label="Деревья" placeholder="my_tree.dae" />
        <BngInput v-model="draft.customSections" :disabled="saving" :maxlength="512" label="Отбойники" placeholder="my_rail.dae" />
      </details>
      <div class="actions">
        <BngButton :disabled="saving || !changed" @click="save(false)">Сохранить</BngButton>
        <BngButton accent="secondary" :disabled="saving" @click="save(true)">По умолчанию</BngButton>
      </div>
      <p class="notice" role="status">{{ message || "Новые значения вступят в силу при следующей загрузке карты." }}</p>
      <section v-if="report">
        <h3>Диагностика • {{ modes[report.mode] || report.mode }}</h3>
        <p v-if="report.mode === 'fallback'" class="notice">На всей карте восстановлены штатные столкновения. Проверь причину ниже.</p>
        <p v-if="report.mode === 'conflict'">Отключи предыдущие моды Neiro и перезапусти игру.</p>
        <p v-if="report.stats.reason">{{ report.stats.reason }}</p>
        <template v-if="report.mode === 'ready'">
          <div v-for="row in rows" :key="row[0]" class="metric"><span>{{ row[0] }}</span><strong>{{ row[1] }}</strong></div>
          <p>Время Lua относится только к работе мода. Долгие кадры учитывают всю игру.</p>
        </template>
      </section>
    </template>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref } from "vue"
import { callLua } from "./bridge.js"
import { BngButton, BngInput, BngSlider, BngSwitch } from "@/common/components/base"

const groups = [
  { key:"tree", label:"Деревья", toggles:[["trees","Ломаемые деревья"],["bushes","Кусты со столкновениями"]],
    controls:[["treeStrength","Прочность",25,200,5,"%"],["treeMass","Вес",75,200,5,"%"],["maxTrees","Базовый запас моделей",4,16,1,""]] },
  { key:"rail", label:"Отбойники", toggles:[["rails","Деформируемые отбойники"],["posts","Отдельные стойки"]],
    controls:[["railStrength","Прочность",25,200,5,"%"],["railMass","Вес",75,200,5,"%"],["maxSections","Базовый запас моделей",8,32,1,""]] },
  { key:"pole", label:"Столбы", toggles:[["poles","Фонари и электрические столбы"]],
    controls:[["poleStrength","Прочность",25,200,5,"%"],["poleMass","Вес",75,200,5,"%"]] },
  { key:"common", label:"Подготовка столкновений", toggles:[["adaptive","Распределять нагрузку по кадрам и сокращать прогноз при низком FPS"]],
    controls:[["radius","Предел дальности прогноза",40,155,5," м"]] }
]
const modes = {idle:"Карта не загружена", prepared:"Подготовка", ready:"Работает", empty:"Нет подходящих объектов", off:"Отключено", conflict:"Конфликт модов", fallback:"Штатная физика"}
const draft=ref(null), saved=ref(""), report=ref(null), message=ref(""), saving=ref(false)
const changed=computed(()=> JSON.stringify(draft.value)!==saved.value)
const ms=x=>Number(x || 0).toFixed(2)+" мс"
const rows=computed(()=>{
  const s=report.value.stats
  return [
    ["Деревья / отбойники / столбы",[s.tree,s.rail,s.pole].join(" / ")],
    ["Стволов в группах",s.clusterTrunks],["Резерв деревьев",s.reserve || 0],["Дополнительных одиночных деревьев",s.extraSingles],["Активно / подготовлено моделей",[s.active,s.poolSize].join(" / ")],
    ["Стыковок ленты / разрывов ленты",[s.joined || 0,s.tears || 0].join(" / ")],
    ["Деревьев с измеренным диаметром",s.measuredTrees || 0],
    ["Активаций / повреждений",[s.activations,s.hits].join(" / ")],
    ["Замен сходной моделью",s.borrowed],["Пересборок столкновений",s.rebuilds],
    ["Активаций за кадр, максимум",s.maxFrameActivations || 0],["Отложено из-за нагрузки",s.budgetDeferred || 0],
    ["Случаев нехватки моделей",s.urgentMisses || 0],["Объектов со штатной физикой после нехватки",s.localStock || 0],
    ["Самая долгая аварийная пересборка",ms(s.maxRecoveryMs)],
    ["Подготовка карты",ms(s.inventoryMs+(s.planMs || 0)+s.preloadMs+s.prepareMs+s.rebuildMs)],
    ["Самая долгая активация",ms(s.maxSwitchMs)],["Максимум Lua за кадр",ms(s.maxLuaMs)],
    ["Кадры дольше 50 мс / всего",[s.slowFrames,s.frames].join(" / ")]
  ]
})
async function read(){
  const o=await callLua("extensions.neiroLab.getSettings")
  if(typeof o?.trees!=="boolean") throw Error("missing settings")
  draft.value={...o}
  saved.value=JSON.stringify(o)
}
async function save(reset){
  saving.value=true
  try{
    const success=reset ? await callLua("extensions.neiroLab.resetSettings") : await callLua("extensions.neiroLab.applySettings",{...draft.value})
    if(!success) throw Error("save failed")
    await read()
    message.value="Сохранено. Перезагрузи карту для применения."
  }catch{message.value="Не удалось сохранить настройки."}
  finally{saving.value=false}
}
let interval
async function refresh(){
  const r=await callLua("extensions.neiroLab.getStatus")
  if(r?.stats) report.value=r
}
onMounted(async()=>{
  interval=setInterval(refresh,1500)
  try{await read(); await refresh()}catch{message.value="Не удалось получить настройки мода."}
})
onUnmounted(()=>clearInterval(interval))
</script>
<style scoped>
.lab,section,details { display:grid; gap:.65rem; padding:.85rem; background:rgba(21,24,29,.92); border-radius:.35rem; }
section,details { background:rgba(255,255,255,.055); }
.heading,.actions,.metric { display:flex; align-items:center; justify-content:space-between; gap:.6rem; flex-wrap:wrap; }
.actions { justify-content:flex-start; }
.control { display:grid; grid-template-columns:1fr auto; gap:.18rem .8rem; }
.control > :last-child { grid-column:1 / -1; }
h2,h3,p { margin:0; }
h2 { font-size:1.16rem; }
h3 { font-size:1rem; }
summary { cursor:pointer; }
p { color:#c6cbd1; font-size:.94rem; overflow-wrap:anywhere; }
.notice,.control strong,.heading strong { color:#ffb16b; }
strong { font-variant-numeric:tabular-nums; }
</style>


