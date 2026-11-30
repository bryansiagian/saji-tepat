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
      <span class="vf-badge">1</span>
      <span class="vf-torch">
        <svg viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">
          <path d="M18 6c0 2-2 2-2 4v10a2 2 0 0 1-2 2h-4a2 2 0 0 1-2-2V10c0-2-2-2-2-4V2h12z" />
          <line x1="6" y1="6" x2="18" y2="6" />
          <line x1="2" y1="2" x2="22" y2="22" />
        </svg>
      </span>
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
/* Kotak bidik di atas scan_menu.png: mengisi penuh frame kamera dengan catatan tulisan tangan tanpa bar hitam. */
.vf-box {
  position: absolute;
  top: 9.2%;
  left: 4.8%;
  right: 4.9%;
  bottom: 15.3%;
  border-radius: 16px;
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
.vf-badge,
.vf-torch {
  position: absolute;
  top: 10px;
  display: grid;
  place-items: center;
  height: 24px;
  border-radius: 99px;
  background: rgba(15, 23, 19, 0.62);
  color: #fff;
}
.vf-badge {
  left: 10px;
  min-width: 24px;
  padding: 0 7px;
  font-size: 10px;
  font-weight: 800;
}
.vf-torch {
  right: 10px;
  width: 24px;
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
    top: 10%;
  }
  50% {
    top: 78%;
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
  top: 40px;
  left: 12px;
  border-top-width: 3px;
  border-left-width: 3px;
  border-top-left-radius: 4px;
}
.vf-c.tr {
  top: 40px;
  right: 12px;
  border-top-width: 3px;
  border-right-width: 3px;
  border-top-right-radius: 4px;
}
.vf-c.bl {
  bottom: 38px;
  left: 12px;
  border-bottom-width: 3px;
  border-left-width: 3px;
  border-bottom-left-radius: 4px;
}
.vf-c.br {
  bottom: 38px;
  right: 12px;
  border-bottom-width: 3px;
  border-right-width: 3px;
  border-bottom-right-radius: 4px;
}
.vf-pill {
  position: absolute;
  left: 50%;
  bottom: 10px;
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
