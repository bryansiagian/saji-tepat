<script setup lang="ts">
/** Bingkai jendela browser untuk memamerkan tampilan web/dashboard. */
defineProps<{ url?: string }>()
</script>

<template>
  <div class="browser" role="img" aria-label="Mockup dashboard web SajiTepat">
    <div class="bar" aria-hidden="true">
      <span class="dots"><i /><i /><i /></span>
      <span class="url">{{ url ?? 'sajitepat.app' }}</span>
      <span class="sp" />
    </div>
    <div class="view"><slot /></div>
  </div>
</template>

<style scoped>
.browser { border-radius: 16px; overflow: hidden; background: #fff; border: 1px solid var(--line); box-shadow: 0 50px 100px -40px rgba(15, 33, 25, 0.45), 0 20px 40px -24px rgba(15, 33, 25, 0.25); }
.bar { display: flex; align-items: center; gap: 12px; padding: 10px 14px; background: #f1ede5; border-bottom: 1px solid var(--line); }
.dots { display: inline-flex; gap: 6px; }
.dots i { width: 11px; height: 11px; border-radius: 50%; background: #e1d9cb; }
.dots i:nth-child(1) { background: #ef7a63; } .dots i:nth-child(2) { background: #f2c14e; } .dots i:nth-child(3) { background: #5cc283; }
.url { flex: 1; max-width: 360px; margin: 0 auto; text-align: center; font-size: 0.78rem; color: var(--muted); background: #fff; border-radius: 8px; padding: 4px 12px; }
.sp { width: 45px; }
.view { background: var(--bg); }
</style>
