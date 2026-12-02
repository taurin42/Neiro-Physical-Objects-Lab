import { h, shallowReactive, watchEffect } from "vue"
import SettingsPanel from "./GuardrailSettings.vue"

const categoryId = "neiro-physical-objects"
const panelName = "GuardrailSettings"
const registryKey = Symbol.for("neiro.physicalObjects.settings")

function installRegistry(app) {
  const panels = shallowReactive(new Map())
  app.component("NeiroPhysicalObjectSettings", {
    setup() {
      return () => Array.from(panels).sort(([a], [b]) => a.localeCompare(b))
        .map(([key, panel]) => h(panel, { key }))
    },
  })

  // OptionsBody receives the reactive layout for this particular settings screen.
  // Insert the category after Gameplay's last child each time a fresh layout loads.
  app.mixin({
    mounted() {
      const props = this.$props
      if (!props?.options?.layout || !("subcategoriesView" in props)) return
      watchEffect(() => {
        const categories = props.options.layout.value?.items
        if (!categories) return
        const current = categories.findIndex(category => category.categoryId === categoryId)
        if (!panels.size) {
          if (current >= 0) categories.splice(current, 1)
          return
        }
        if (current >= 0) return
        const gameplay = categories.findIndex(category => category.categoryId === "gameplay")
        if (gameplay < 0) return
        let index = gameplay + 1
        while (categories[index]?.subcategory) index++
        categories.splice(index, 0, {
          categoryId, subcategory: true, label: "Физические объекты", icon: "wrench",
          items: [{
            label: "Физические объекты", itemType: "subpage",
            component: "NeiroPhysicalObjectSettings", search: ["label"],
          }],
        })
      })
    },
  })
  return panels
}

let registry
export function onLoad() {
  const app = document.getElementById("vue-app")?.__vue_app__
  if (!app) throw new Error("BeamNG settings UI is unavailable")
  registry = app[registryKey] ?? (app[registryKey] = installRegistry(app))
  registry.set(panelName, SettingsPanel)
}

export function onUnload() {
  registry?.delete(panelName)
}
