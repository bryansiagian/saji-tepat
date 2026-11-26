<script setup lang="ts">
// Input porsi dengan tombol −/+. Kosong = null (tidak diketahui), BUKAN nol.
import { Minus, Plus } from 'lucide-vue-next'
import NumField from './NumField.vue'

const props = defineProps<{ modelValue: number | null; label?: string; color?: string; invalid?: boolean; disabled?: boolean; big?: boolean }>()
const emit = defineEmits<{ 'update:modelValue': [number | null] }>()

function step(d: number) {
  const v = props.modelValue ?? 0
  emit('update:modelValue', Math.max(0, Math.min(100000, v + d)))
}
</script>

<template>
  <div class="sf" :class="{ big }">
    <span v-if="label" class="sf-label"><i v-if="color" :style="{ background: color }" />{{ label }}</span>
    <div class="sf-box" :class="{ invalid, disabled }">
      <button type="button" class="sf-btn" :disabled="disabled || !modelValue" :aria-label="`Kurangi ${label ?? ''}`" @click="step(-1)"><Minus :size="16" /></button>
      <NumField :model-value="modelValue" :label="label" :disabled="disabled" class="sf-in" @update:model-value="emit('update:modelValue', $event)" />
      <button type="button" class="sf-btn plus" :disabled="disabled" :aria-label="`Tambah ${label ?? ''}`" @click="step(1)"><Plus :size="16" /></button>
    </div>
  </div>
</template>

<style scoped>
.sf { display: flex; flex-direction: column; gap: 6px; min-width: 0; }
.sf-label { display: inline-flex; align-items: center; gap: 6px; font-size: 0.8rem; font-weight: 700; color: var(--ink-2); }
.sf-label i { width: 8px; height: 8px; border-radius: 50%; display: inline-block; }
.sf-box {
  display: flex; align-items: center; gap: 4px; height: 48px; padding: 0 6px; border-radius: 12px;
  border: 1px solid var(--line-strong); background: var(--surface); transition: border-color 0.15s, box-shadow 0.15s;
}
.sf-box:focus-within { border-color: var(--brand); box-shadow: var(--focus); }
.sf-box.invalid { border-color: var(--danger); background: var(--danger-50); }
.sf-box.disabled { background: var(--surface-2); }
.sf-btn {
  width: 32px; height: 32px; flex: none; border: 0; border-radius: 9px; background: var(--surface-2); color: var(--ink-2);
  display: grid; place-items: center; cursor: pointer; transition: background 0.15s;
}
.sf-btn:hover:not(:disabled) { background: var(--line); }
.sf-btn:disabled { opacity: 0.4; cursor: not-allowed; }
.sf-in { border: 0 !important; box-shadow: none !important; background: transparent !important; height: 40px; padding: 0 2px; text-align: center !important; font-weight: 800; font-size: 1.05rem; min-width: 0; }
.invalid .sf-in { color: var(--danger); }
.big .sf-box { height: 60px; padding: 0 8px; border-radius: 16px; background: var(--surface-2); }
.big .sf-btn { width: 44px; height: 44px; border-radius: 12px; background: var(--surface); border: 1px solid var(--line-strong); }
.big .sf-btn.plus { background: var(--brand); color: #fff; border-color: var(--brand); }
.big .sf-btn.plus:hover:not(:disabled) { background: var(--brand-600); }
.big .sf-in { font-size: 1.6rem; letter-spacing: -0.03em; }
</style>
