<script setup lang="ts">
import { computed } from 'vue'
import type { Category } from '../api/types'

/** Nilai filter: '' = semua, 'none' = tanpa kategori, selain itu id kategori. */
const model = defineModel<string>({ required: true })
const props = defineProps<{ categories: Category[]; items: { category_id: string | null }[] }>()

const count = (id: string) =>
  id === '' ? props.items.length : props.items.filter((i) => (id === 'none' ? i.category_id === null : i.category_id === id)).length
const chips = computed(() => [
  { id: '', label: 'Semua' },
  ...props.categories.map((c) => ({ id: c.id, label: c.name })),
  ...(props.items.some((i) => i.category_id === null) && props.categories.length ? [{ id: 'none', label: 'Tanpa kategori' }] : []),
])
</script>

<template>
  <div v-if="categories.length" class="cat-filter" role="tablist" aria-label="Filter kategori">
    <button v-for="c in chips" :key="c.id" type="button" role="tab" class="cf" :class="{ on: model === c.id }" :aria-selected="model === c.id" @click="model = c.id">
      {{ c.label }} <span class="n num">{{ count(c.id) }}</span>
    </button>
    <slot />
  </div>
</template>

<style scoped>
.cat-filter { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin-bottom: 16px; }
.cf { display: inline-flex; align-items: center; gap: 6px; padding: 7px 14px; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); font: inherit; font-size: 0.86rem; font-weight: 650; color: var(--ink-2); cursor: pointer; transition: border-color 0.15s, background 0.15s; }
.cf:hover { border-color: var(--line-strong); }
.cf .n { font-size: 0.74rem; padding: 1px 7px; border-radius: 99px; background: var(--surface-2); color: var(--muted); }
.cf.on { background: var(--brand); border-color: var(--brand); color: #fff; }
.cf.on .n { background: rgba(255, 255, 255, 0.2); color: #fff; }
</style>
