<script setup lang="ts">
import { CheckCircle2, AlertCircle, Info } from 'lucide-vue-next'
import { toasts } from '../lib/toast'
</script>

<template>
  <div class="toasts" role="status" aria-live="polite">
    <TransitionGroup name="toast">
      <div v-for="t in toasts" :key="t.id" class="toast" :class="t.kind">
        <CheckCircle2 v-if="t.kind === 'ok'" :size="18" />
        <AlertCircle v-else-if="t.kind === 'error'" :size="18" />
        <Info v-else :size="18" />
        <span>{{ t.text }}</span>
      </div>
    </TransitionGroup>
  </div>
</template>

<style scoped>
.toasts { position: fixed; right: 20px; bottom: 20px; display: flex; flex-direction: column; gap: 8px; z-index: 100; max-width: min(420px, calc(100vw - 40px)); }
.toast { display: flex; align-items: flex-start; gap: 10px; padding: 12px 14px; border-radius: 12px; background: var(--ink); color: #fff; box-shadow: var(--shadow-lg); font-size: 0.9rem; font-weight: 550; }
.toast.ok svg { color: #6fdca6; }
.toast.error { background: #7d1f16; }
.toast.info svg { color: #9cc3f0; }
.toast-enter-active, .toast-leave-active { transition: all 0.22s ease; }
.toast-enter-from, .toast-leave-to { opacity: 0; transform: translateY(8px); }
@media (max-width: 860px) { .toasts { bottom: 84px; right: 12px; left: 12px; max-width: none; } }
</style>
