import { reactive } from 'vue'

export type ToastKind = 'ok' | 'error' | 'info'
export interface Toast { id: number; kind: ToastKind; text: string }

export const toasts = reactive<Toast[]>([])
let seq = 0

export function toast(text: string, kind: ToastKind = 'ok', ms = 3800) {
  const id = ++seq
  toasts.push({ id, kind, text })
  setTimeout(() => {
    const i = toasts.findIndex((t) => t.id === id)
    if (i >= 0) toasts.splice(i, 1)
  }, ms)
}
