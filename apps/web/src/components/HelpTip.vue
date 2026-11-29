<script setup lang="ts">
import { ref } from 'vue'
import { HelpCircle } from 'lucide-vue-next'
import Modal from './Modal.vue'

export interface HelpItem {
  label?: string
  text: string
}

withDefaults(
  defineProps<{
    title: string
    subtitle?: string
    items?: HelpItem[]
    size?: 'sm' | 'md'
    wide?: boolean
  }>(),
  { size: 'md', wide: false },
)

const open = ref(false)
</script>

<template>
  <button
    type="button"
    class="help-btn"
    :class="size"
    :aria-label="`Informasi: ${title}`"
    :title="title"
    @click.stop.prevent="open = true"
  >
    <HelpCircle :size="size === 'sm' ? 15 : 18" aria-hidden="true" />
  </button>

  <Modal v-if="open" :title="title" :subtitle="subtitle" :wide="wide" @close="open = false">
    <div class="help-body">
      <ul v-if="items?.length" class="help-list">
        <li v-for="(it, idx) in items" :key="idx">
          <b v-if="it.label">{{ it.label }}: </b>{{ it.text }}
        </li>
      </ul>
      <slot />
    </div>
    <template #footer>
      <button type="button" class="btn btn-primary" @click="open = false">Mengerti</button>
    </template>
  </Modal>
</template>

<style scoped>
.help-btn {
  display: inline-grid;
  place-items: center;
  border-radius: 999px;
  border: 1px solid var(--line);
  background: var(--surface);
  color: var(--muted);
  cursor: pointer;
  flex: none;
  padding: 0;
  transition: border-color 0.15s, color 0.15s, background 0.15s;
}
.help-btn.sm {
  width: 22px;
  height: 22px;
}
.help-btn.md {
  width: 30px;
  height: 30px;
}
.help-btn:hover {
  border-color: var(--brand);
  color: var(--brand);
  background: var(--brand-50);
}
.help-btn:focus-visible {
  outline: none;
  box-shadow: var(--focus);
}

.help-body {
  display: flex;
  flex-direction: column;
  gap: 14px;
  color: var(--ink-2);
  font-size: 0.92rem;
  line-height: 1.55;
}
.help-list {
  margin: 0;
  padding-left: 18px;
  display: grid;
  gap: 8px;
}
.help-list b {
  color: var(--ink);
}
</style>
