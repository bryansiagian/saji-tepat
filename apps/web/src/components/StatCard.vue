<script setup lang="ts">
defineProps<{ label: string; value: string; hint?: string; color?: string; icon?: object }>()
</script>

<template>
  <div class="stat card">
    <div class="top">
      <span class="label">{{ label }}</span>
      <span v-if="icon" class="ic" :style="{ color: color, background: color ? color + '14' : undefined }"><component :is="icon" :size="18" /></span>
    </div>
    <div class="value num" :style="{ color: color }">{{ value }}</div>
    <div v-if="hint" class="hint">{{ hint }}</div>
  </div>
</template>

<style scoped>
.stat { padding: 16px 18px; display: flex; flex-direction: column; gap: 4px; }
.top { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
.label { font-size: 0.8rem; font-weight: 650; color: var(--muted); }
.ic { width: 32px; height: 32px; border-radius: 10px; display: grid; place-items: center; background: var(--line-2); }
.value { font-size: 1.65rem; font-weight: 800; letter-spacing: -0.02em; line-height: 1.15; color: var(--ink); }
.hint { font-size: 0.78rem; color: var(--muted); line-height: 1.35; }
@media (max-width: 520px) { .value { font-size: 1.3rem; } .stat { padding: 14px; } }
</style>
