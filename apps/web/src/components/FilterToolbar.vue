<script setup lang="ts">
import { Search, Tag, X } from 'lucide-vue-next'
import type { Category } from '../api/types'

/**
 * Toolbar pencarian & filter seragam untuk seluruh halaman Web:
 * - Kiri: kotak cari (Search) + dropdown kategori (atau slot `left-extra`).
 * - Kanan: kontrol khusus halaman (rentang waktu, filter status, dll.) via slot `right`.
 */
withDefaults(defineProps<{
  placeholder?: string
  categories?: Category[]
  hasUncategorized?: boolean
  showCategory?: boolean
}>(), {
  placeholder: 'Cari menu…',
  categories: () => [],
  hasUncategorized: false,
  showCategory: false,
})

const q = defineModel<string>('q', { default: '' })
const category = defineModel<string>('category', { default: '' })
</script>

<template>
  <div class="ftb">
    <div class="ftb-left">
      <div class="ftb-search card">
        <Search :size="18" />
        <input v-model="q" class="ftb-in" :placeholder="placeholder" :aria-label="placeholder" />
        <button v-if="q" type="button" class="ftb-clear" aria-label="Hapus pencarian" @click="q = ''"><X :size="15" /></button>
      </div>
      <div v-if="showCategory && categories.length" class="ftb-box card">
        <Tag :size="16" />
        <select v-model="category" class="ftb-sel" aria-label="Filter kategori">
          <option value="">Semua kategori</option>
          <option v-for="c in categories" :key="c.id" :value="c.id">{{ c.name }}</option>
          <option v-if="hasUncategorized" value="none">Tanpa kategori</option>
        </select>
      </div>
      <slot name="left" />
    </div>
    <div v-if="$slots.right" class="ftb-right">
      <slot name="right" />
    </div>
  </div>
</template>

<style scoped>
.ftb {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  flex-wrap: wrap;
  margin-bottom: 14px;
}
.ftb-left {
  display: flex;
  align-items: center;
  gap: 10px;
  flex: 1 1 320px;
  min-width: 0;
  flex-wrap: wrap;
}
.ftb-right {
  display: flex;
  align-items: center;
  gap: 10px;
  flex-wrap: wrap;
  margin-left: auto;
}
.ftb-search {
  flex: 1 1 220px;
  max-width: 420px;
  min-width: 180px;
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 0 14px;
  height: 46px;
  color: var(--muted);
}
.ftb-search:focus-within {
  border-color: var(--brand);
  box-shadow: var(--focus);
}
.ftb-in {
  flex: 1;
  border: 0;
  outline: none;
  background: transparent;
  font: inherit;
  font-size: 0.92rem;
  color: var(--ink);
  min-width: 0;
}
.ftb-clear {
  border: 0;
  background: var(--surface-2);
  border-radius: 50%;
  width: 26px;
  height: 26px;
  display: grid;
  place-items: center;
  cursor: pointer;
  color: var(--muted);
  flex: none;
}
.ftb-box,
:deep(.ftb-box) {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 0 14px;
  height: 46px;
  color: var(--muted);
  min-width: 0;
}
.ftb-box:focus-within,
:deep(.ftb-box:focus-within) {
  border-color: var(--brand);
  box-shadow: var(--focus);
}
.ftb-sel,
:deep(.ftb-sel) {
  flex: 1;
  min-width: 0;
  border: 0;
  outline: none;
  background: transparent;
  font: inherit;
  font-size: 0.88rem;
  font-weight: 600;
  color: var(--ink);
  cursor: pointer;
}
@media (max-width: 720px) {
  .ftb {
    align-items: stretch;
  }
  .ftb-left,
  .ftb-right {
    flex: 1 1 100%;
    margin-left: 0;
  }
  .ftb-search {
    max-width: none;
    flex: 1 1 100%;
  }
  .ftb-box,
  :deep(.ftb-box) {
    flex: 1 1 160px;
  }
}
</style>
