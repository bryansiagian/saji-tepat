<script setup lang="ts">
defineProps<{ size?: number; light?: boolean; mark?: boolean; stacked?: boolean }>()
</script>

<template>
  <span class="logo" :class="{ light, stacked }">
    <span class="mark" :style="{ width: (size || 34) + 'px', height: (size || 34) + 'px' }">
      <img src="/logo.png" alt="" />
    </span>
    <span v-if="!mark" class="word">Saji<b>Tepat</b></span>
  </span>
</template>

<style scoped>
.logo { display: inline-flex; align-items: center; gap: 10px; }
.mark { display: grid; place-items: center; flex: none; }
.mark img { width: 100%; height: 100%; object-fit: contain; display: block; }
.light .mark { background: #fbf6ec; border-radius: 28%; padding: 4px; box-sizing: content-box; }
.word { font-size: 1.2rem; font-weight: 650; letter-spacing: -0.02em; color: var(--ink); }
.word b { font-weight: 800; color: var(--brand); }
.light .word { color: #fff; }
.light .word b { color: #fadcc8; }
/* Versi bertumpuk: logo di atas, tulisan SajiTepat tepat di bawahnya (rata tengah). */
.stacked { flex-direction: column; gap: 8px; }
.stacked .word { font-size: 1.45rem; line-height: 1; }
</style>
