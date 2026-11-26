<script setup lang="ts">
// Input angka porsi yang bisa kosong. Kosong = null (tidak diketahui), BUKAN nol.
import { computed } from 'vue'

const props = defineProps<{ modelValue: number | null; placeholder?: string; invalid?: boolean; small?: boolean; label?: string; disabled?: boolean }>()
const emit = defineEmits<{ 'update:modelValue': [number | null] }>()

const text = computed(() => (props.modelValue === null || props.modelValue === undefined ? '' : String(props.modelValue)))

function onInput(e: Event) {
  const el = e.target as HTMLInputElement
  const digits = el.value.replace(/[^0-9]/g, '')
  if (digits !== el.value) el.value = digits
  emit('update:modelValue', digits === '' ? null : Math.min(Number(digits), 100000))
}
</script>

<template>
  <input
    class="input num"
    :class="{ invalid, sm: small }"
    type="text"
    inputmode="numeric"
    autocomplete="off"
    :aria-label="label"
    :value="text"
    :placeholder="placeholder ?? '—'"
    :disabled="disabled"
    @input="onInput"
  />
</template>
