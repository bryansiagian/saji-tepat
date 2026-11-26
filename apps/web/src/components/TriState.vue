<script setup lang="ts">
// Pilihan stok habis: Ya / Tidak / Tidak tahu (null).
defineProps<{ modelValue: boolean | null; disabled?: boolean; small?: boolean }>()
const emit = defineEmits<{ 'update:modelValue': [boolean | null] }>()
</script>

<template>
  <div class="tri" :class="{ small }" role="radiogroup" aria-label="Stok habis">
    <button type="button" :class="{ on: modelValue === true, yes: true }" :disabled="disabled" :aria-checked="modelValue === true" role="radio" @click="emit('update:modelValue', true)">Habis</button>
    <button type="button" :class="{ on: modelValue === false }" :disabled="disabled" :aria-checked="modelValue === false" role="radio" @click="emit('update:modelValue', false)">Tidak</button>
    <button type="button" :class="{ on: modelValue === null }" :disabled="disabled" :aria-checked="modelValue === null" role="radio" title="Tidak tahu" @click="emit('update:modelValue', null)">{{ small ? '?' : 'Tidak tahu' }}</button>
  </div>
</template>

<style scoped>
.tri { display: inline-flex; border-radius: 12px; padding: 4px; background: var(--line); height: 48px; align-items: stretch; gap: 2px; }
.tri.small { height: 38px; }
.tri button { border: 0; background: transparent; font: inherit; font-size: 0.82rem; font-weight: 700; color: var(--muted); padding: 0 12px; border-radius: 9px; cursor: pointer; white-space: nowrap; }
.tri button.on { background: var(--surface); color: var(--ink); box-shadow: var(--shadow-sm); }
.tri button.yes.on { background: var(--c-stockout); color: #fff; }
.tri button:disabled { opacity: 0.5; cursor: not-allowed; }
</style>
