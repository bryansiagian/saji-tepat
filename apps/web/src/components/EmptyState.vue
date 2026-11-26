<script setup lang="ts">
defineProps<{ title: string; text?: string; icon?: object }>()
</script>

<template>
  <div class="empty">
    <div v-if="icon" class="ic"><component :is="icon" :size="26" /></div>
    <h3>{{ title }}</h3>
    <p v-if="text" class="muted">{{ text }}</p>
    <div v-if="$slots.default" class="actions"><slot /></div>
  </div>
</template>

<style scoped>
.empty { text-align: center; padding: 40px 20px; display: flex; flex-direction: column; align-items: center; gap: 8px; }
.ic { width: 56px; height: 56px; border-radius: 18px; background: var(--brand-50); color: var(--brand); display: grid; place-items: center; margin-bottom: 6px; }
p { max-width: 420px; font-size: 0.9rem; }
.actions { margin-top: 10px; display: flex; gap: 10px; flex-wrap: wrap; justify-content: center; }
</style>
