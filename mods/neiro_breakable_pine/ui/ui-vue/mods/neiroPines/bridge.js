import { useBridge } from "@/bridge"

export function callLua(path, ...args) {
  const { api } = useBridge()
  const serialized = args.map(value => api.serializeToLua(value)).join(",")
  return new Promise(resolve => api.engineLua(`${path}(${serialized})`, resolve))
}
