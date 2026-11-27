<script setup lang="ts">
// Input Rupiah dengan pemisah ribuan otomatis (120000 → 120.000). Kosong = null.
import { computed, nextTick } from 'vue'

const props = defineProps<{ modelValue: number | null; placeholder?: string; invalid?: boolean; label?: string; disabled?: boolean }>()
const emit = defineEmits<{ 'update:modelValue': [number | null] }>()

const MAX = 1_000_000_000 // Rp 1 miliar, batas wajar harga per porsi
const fmt = (n: number) => n.toLocaleString('id-ID')
const text = computed(() => (props.modelValue === null || props.modelValue === undefined ? '' : fmt(props.modelValue)))

function onInput(e: Event) {
  const el = e.target as HTMLInputElement
  // Simpan posisi kursor sebagai "jumlah digit di kiri kursor" agar tidak lompat saat titik ditambahkan.
  const digitsLeft = el.value.slice(0, el.selectionStart ?? el.value.length).replace(/\D/g, '').length
  const digits = el.value.replace(/\D/g, '').replace(/^0+(?=\d)/, '')
  const value = digits === '' ? null : Math.min(Number(digits), MAX)
  const formatted = value === null ? '' : fmt(value)
  el.value = formatted
  emit('update:modelValue', value)
  nextTick(() => {
    if (document.activeElement !== el) return
    let pos = 0
    let seen = 0
    while (pos < formatted.length && seen < digitsLeft) {
      if (/\d/.test(formatted[pos])) seen++
      pos++
    }
    el.setSelectionRange(pos, pos)
  })
}
</script>

<template>
  <div class="money" :class="{ disabled }">
    <span class="rp">Rp</span>
    <input
      class="input num"
      :class="{ invalid }"
      type="text"
      inputmode="numeric"
      autocomplete="off"
      :aria-label="label"
      :value="text"
      :placeholder="placeholder ?? '—'"
      :disabled="disabled"
      @input="onInput"
    />
  </div>
</template>

<style scoped>
.money { position: relative; }
.rp { position: absolute; left: 14px; top: 50%; transform: translateY(-50%); color: var(--muted); font-weight: 600; font-size: 0.9rem; pointer-events: none; }
.money .input { width: 100%; padding-left: 42px; }
</style>
