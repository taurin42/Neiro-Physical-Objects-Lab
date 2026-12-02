<template>
  <div class="tree-settings">
    <h2>Ломаемые деревья</h2>
    <p v-if="!draft" role="status">{{ status || "Загрузка настроек…" }}</p>
    <template v-else>
      <BngSwitch v-model="draft.enabled" :disabled="saving">Подменять деревья</BngSwitch>
      <BngSwitch v-model="draft.bushes" :disabled="saving">Подменять кусты</BngSwitch>
      <BngSwitch v-model="draft.adaptive" :disabled="saving">Снижать лимит физичных объектов при низком FPS</BngSwitch>

      <div class="slider-setting">
        <span>Максимум деревьев рядом</span>
        <strong>{{ draft.maxTrees }}</strong>
        <BngSlider v-model="draft.maxTrees" :min="1" :max="10" :step="1" :disabled="saving" />
      </div>
      <div class="slider-setting">
        <span>Максимальная дальность подмены</span>
        <strong>{{ draft.radius }} м</strong>
        <BngSlider v-model="draft.radius" :min="35" :max="155" :step="5" :disabled="saving" />
      </div>

      <div class="custom-models">
        <BngInput v-model="draft.extraTrees" :disabled="saving" :maxlength="512"
          label="Дополнительные модели деревьев" placeholder="Например, model01.dae, model02.dae" />
        <small>Если мод не распознал дерево на пользовательской карте, впиши имя его модели.</small>
      </div>

      <div class="actions">
        <BngButton :disabled="saving || !changed" @click="save(false)">Применить</BngButton>
        <BngButton accent="secondary" :disabled="saving" @click="save(true)">По умолчанию</BngButton>
      </div>
      <span class="status" role="status">{{ status }}</span>
    </template>
  </div>
</template>

<script setup>
import { computed, onMounted, ref } from "vue"
import { callLua } from "./bridge.js"
import { BngButton, BngInput, BngSlider, BngSwitch } from "@/common/components/base"

const draft = ref(null)
const saved = ref("")
const saving = ref(false)
const status = ref("")
const changed = computed(() => JSON.stringify(draft.value) !== saved.value)

async function load() {
  const values = await callLua("extensions.neiroPines.getSettings")
  if (!values || typeof values.enabled !== "boolean") throw new Error("Missing tree settings")
  draft.value = { ...values }
  saved.value = JSON.stringify(values)
}

async function save(reset) {
  saving.value = true
  status.value = ""
  try {
    const success = reset
      ? await callLua("extensions.neiroPines.resetSettings")
      : await callLua("extensions.neiroPines.applySettings", { ...draft.value })
    if (!success) throw new Error("Could not save settings")
    await load()
    status.value = "Настройки сохранены."
  } catch {
    status.value = "Не удалось сохранить настройки."
  } finally {
    saving.value = false
  }
}

onMounted(async () => {
  try {
    await load()
  } catch {
    status.value = "Не удалось загрузить настройки."
  }
})
</script>

<style scoped>
.tree-settings {
  display: grid;
  align-content: start;
  gap: 0.65rem;
  padding: 0.8rem;
  background: rgba(26, 28, 32, 0.9); border-radius: 0.25rem; margin-bottom: 0.6rem;
}

h2, p {
  margin: 0;
}

h2 {
  margin-bottom: 0.25rem;
  font-size: 1.1rem;
}

.slider-setting {
  display: grid;
  grid-template-columns: 1fr auto;
  gap: 0.1rem 1rem;
}

.slider-setting > :last-child {
  grid-column: 1 / -1;
}

.custom-models {
  display: grid;
  gap: 0.3rem;
}

.custom-models small, .status {
  color: var(--bng-cool-gray-200, #ccc);
}

.actions {
  display: flex;
  gap: 0.5rem;
  flex-wrap: wrap;
  margin-top: 0.3rem;
}

.status {
  min-height: 1.1em;
}
</style>

