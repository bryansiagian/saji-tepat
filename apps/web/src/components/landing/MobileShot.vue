<script setup lang="ts">
/**
 * Menampilkan screenshot asli aplikasi Android di dalam PhoneFrame,
 * termasuk overlay kamera scan kertas tulisan tangan beranimasi untuk layar Scan Buku.
 */
defineProps<{ src: string; alt: string; scan?: boolean }>();
</script>

<template>
  <div v-if="scan" class="shot-wrap">
    <img class="shot-img" :src="src" :alt="alt" />
    <div class="vf-box" aria-hidden="true">
      <img class="vf-paper" src="/demo/kertas_catatan.jpg" alt="" />
      <div class="vf-beam" />
      <i class="vf-c tl" /><i class="vf-c tr" /><i class="vf-c bl" /><i class="vf-c br" />
      <span class="vf-pill">Satu halaman penuh di dalam bingkai</span>
    </div>
  </div>
  <img v-else class="shot-img" :src="src" :alt="alt" />
</template>

<style scoped>
.shot-wrap {
  position: relative;
  width: 100%;
  height: 100%;
}
.shot-img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: top center;
  display: block;
}
/* Kotak bidik di atas scan_menu.png: menampilkan foto catatan tulisan tangan + animasi garis scan. */
.vf-box {
  position: absolute;
  top: 17%;
  left: 4.9%;
  right: 4.9%;
  bottom: 29.1%;
  border-radius: 14px;
  overflow: hidden;
  background: #f3ede0;
}
.vf-paper {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: 48% 36%;
  transform: scale(1.36);
  transform-origin: 48% 36%;
  display: block;
}
.vf-beam {
  position: absolute;
  left: 0;
  right: 0;
  height: 36px;
  background: linear-gradient(
    180deg,
    rgba(30, 122, 78, 0) 0%,
    rgba(30, 122, 78, 0.24) 85%,
    rgba(232, 116, 59, 0.9) 100%
  );
  border-bottom: 2px solid #e8743b;
  box-shadow: 0 4px 14px rgba(232, 116, 59, 0.45);
  animation: vf-scan 2.8s ease-in-out infinite;
}
@keyframes vf-scan {
  0%,
  100% {
    top: 6%;
  }
  50% {
    top: 76%;
  }
}
.vf-c {
  position: absolute;
  width: 18px;
  height: 18px;
  border-color: #e8743b;
  border-style: solid;
  border-width: 0;
}
.vf-c.tl {
  top: 10px;
  left: 10px;
  border-top-width: 3px;
  border-left-width: 3px;
  border-top-left-radius: 4px;
}
.vf-c.tr {
  top: 10px;
  right: 10px;
  border-top-width: 3px;
  border-right-width: 3px;
  border-top-right-radius: 4px;
}
.vf-c.bl {
  bottom: 10px;
  left: 10px;
  border-bottom-width: 3px;
  border-left-width: 3px;
  border-bottom-left-radius: 4px;
}
.vf-c.br {
  bottom: 10px;
  right: 10px;
  border-bottom-width: 3px;
  border-right-width: 3px;
  border-bottom-right-radius: 4px;
}
.vf-pill {
  position: absolute;
  left: 50%;
  bottom: 14px;
  transform: translateX(-50%);
  white-space: nowrap;
  padding: 4px 10px;
  border-radius: 99px;
  background: rgba(24, 35, 30, 0.72);
  color: #fff;
  font-size: 9px;
  font-weight: 600;
}
@media (prefers-reduced-motion: reduce) {
  .vf-beam {
    animation: none;
  }
}
</style>
