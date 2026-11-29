<script setup lang="ts">
/**
 * Logo SajiTepat. `animated`: logo dirakit berulang setiap 10 detik —
 * piring muncul → tangan kiri → kanan → atas → logo utuh bertahan → tangan keluar → piring keluar → ulang.
 * Pengguna yang memilih "kurangi animasi" melihat logo diam.
 */
defineProps<{ size?: number; light?: boolean; mark?: boolean; stacked?: boolean; animated?: boolean }>()
</script>

<template>
  <span class="logo" :class="{ light, stacked }">
    <span class="mark" :class="{ anim: animated }" :style="{ width: (size || 34) + 'px', height: (size || 34) + 'px' }">
      <template v-if="animated">
        <img class="still" src="/logo.png" alt="" />
        <span class="layers" aria-hidden="true">
          <img class="l plate" src="/splash/logo_plate.png" alt="" />
          <img class="l hl" src="/splash/logo_hand_left.png" alt="" />
          <img class="l hr" src="/splash/logo_hand_right.png" alt="" />
          <img class="l ht" src="/splash/logo_hand_top.png" alt="" />
        </span>
      </template>
      <img v-else src="/logo.png" alt="" />
    </span>
    <span v-if="!mark" class="word">Saji<b>Tepat</b></span>
  </span>
</template>

<style scoped>
.logo { display: inline-flex; align-items: center; gap: 10px; }
.mark { display: grid; place-items: center; flex: none; position: relative; }
.mark img { width: 100%; height: 100%; object-fit: contain; display: block; }
.light .mark { background: #fbf6ec; border-radius: 28%; padding: 4px; box-sizing: content-box; }
.word { font-size: 1.2rem; font-weight: 650; letter-spacing: -0.02em; color: var(--ink); }
.word b { font-weight: 800; color: var(--brand); }
.light .word { color: #fff; }
.light .word b { color: #fadcc8; }
/* Versi bertumpuk: logo di atas, tulisan SajiTepat tepat di bawahnya (rata tengah). */
.stacked { flex-direction: column; gap: 8px; }
.stacked .word { font-size: 1.45rem; line-height: 1; }

/* ---------- Logo beranimasi (siklus 10 detik) ---------- */
.anim .still { display: none; }
.layers { position: relative; width: 100%; height: 100%; display: block; overflow: hidden; }
.l { position: absolute; inset: 0; width: 100%; height: 100%; opacity: 0; animation-duration: 10s; animation-iteration-count: infinite; animation-timing-function: ease-in-out; }
.plate { animation-name: lg-plate; }
.hl { animation-name: lg-left; }
.hr { animation-name: lg-right; }
.ht { animation-name: lg-top; }

/* Masuk 0–19% · utuh 19–80% · keluar 80–98% (urutan terbalik) · kosong sesaat lalu ulang. */
@keyframes lg-plate {
  0% { opacity: 0; transform: scale(0.2) rotate(-40deg); }
  6% { opacity: 1; transform: scale(1.08) rotate(4deg); }
  8%, 90% { opacity: 1; transform: none; }
  98%, 100% { opacity: 0; transform: scale(0.2) rotate(40deg); }
}
@keyframes lg-left {
  0%, 5% { opacity: 0; transform: translate(-55%, 35%) rotate(-20deg); }
  11%, 86% { opacity: 1; transform: none; }
  92%, 100% { opacity: 0; transform: translate(-55%, 35%) rotate(-20deg); }
}
@keyframes lg-right {
  0%, 9% { opacity: 0; transform: translate(55%, 35%) rotate(20deg); }
  15%, 83% { opacity: 1; transform: none; }
  89%, 100% { opacity: 0; transform: translate(55%, 35%) rotate(20deg); }
}
@keyframes lg-top {
  0%, 13% { opacity: 0; transform: translate(25%, -50%) rotate(14deg); }
  19%, 80% { opacity: 1; transform: none; }
  86%, 100% { opacity: 0; transform: translate(25%, -50%) rotate(14deg); }
}
@media (prefers-reduced-motion: reduce) {
  .anim .still { display: block; }
  .anim .layers { display: none; }
}
</style>
