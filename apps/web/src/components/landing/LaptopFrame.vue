<script setup lang="ts">
/**
 * Bingkai laptop bergaya MacBook (layar tipis + notch, bodi aluminium) — tanpa logo merek.
 * Isi slot selalu dirender pada lebar desain (mis. 1000 px) lalu DIPERKECIL sesuai ruang,
 * sehingga di ponsel pun yang tampak tetap tata letak dashboard desktop, bukan versi sempit.
 */
import { onBeforeUnmount, onMounted, ref } from 'vue'

const props = withDefaults(defineProps<{ designWidth?: number; ratio?: number }>(), { designWidth: 1000, ratio: 16 / 10 })
const display = ref<HTMLElement | null>(null)
const scale = ref(0)
let ro: ResizeObserver | null = null

function measure() {
  if (display.value) scale.value = display.value.clientWidth / props.designWidth
}
onMounted(() => {
  measure()
  // ResizeObserver menangkap perubahan lebar wadah; resize jendela sebagai cadangan.
  if (typeof ResizeObserver !== 'undefined' && display.value) {
    ro = new ResizeObserver(measure)
    ro.observe(display.value)
  }
  window.addEventListener('resize', measure)
})
onBeforeUnmount(() => {
  ro?.disconnect()
  window.removeEventListener('resize', measure)
})
</script>

<template>
  <div class="laptop" role="img" aria-label="Mockup dashboard web SajiTepat di laptop">
    <div class="lid">
      <span class="notch" aria-hidden="true" />
      <div ref="display" class="display" :style="{ aspectRatio: String(ratio) }">
        <div
          class="stage"
          :class="{ pending: !scale }"
          :style="{ width: designWidth + 'px', height: designWidth / ratio + 'px', transform: `scale(${scale})` }"
        >
          <slot />
        </div>
      </div>
    </div>
    <div class="base" aria-hidden="true"><span class="groove" /></div>
  </div>
</template>

<style scoped>
.laptop { width: 100%; max-width: 960px; margin: 0 auto; filter: drop-shadow(0 40px 50px rgba(15, 33, 25, 0.28)); }
.lid {
  position: relative;
  margin: 0 6.5%;
  padding: 1.6% 1.6% 2.2%;
  border-radius: clamp(10px, 2.2vw, 22px) clamp(10px, 2.2vw, 22px) 4px 4px;
  background: #0d0e10;
  box-shadow: inset 0 0 0 1.5px #3a3c40, inset 0 0 0 3px #0d0e10;
}
.notch {
  position: absolute; top: 0; left: 50%; transform: translateX(-50%); z-index: 2;
  width: 11%; height: 2.6%; min-height: 5px;
  background: #0d0e10; border-radius: 0 0 8px 8px;
}
.notch::after {
  content: ''; position: absolute; left: 50%; top: 35%; transform: translateX(-50%);
  width: 5px; height: 5px; border-radius: 50%; background: radial-gradient(circle at 35% 35%, #34465a, #050607 65%);
}
.display { position: relative; overflow: hidden; contain: paint; max-width: 100%; border-radius: 4px; background: var(--bg); }
/* Isi selebar 1000px TIDAK boleh ikut melebarkan halaman: diposisikan absolut, dipotong oleh .display,
   dan disembunyikan sampai skala terukur. */
.stage { position: absolute; top: 0; left: 0; transform-origin: 0 0; }
.stage.pending { visibility: hidden; }
/* Isi browser menempel penuh di layar laptop. */
.stage :deep(.browser) { height: 100%; border: 0; border-radius: 0; box-shadow: none; display: flex; flex-direction: column; }
.stage :deep(.view) { flex: 1; overflow: hidden; }
.stage :deep(.dash) { min-height: 100%; }
.base {
  position: relative;
  height: clamp(10px, 2.4vw, 22px);
  border-radius: 2px 2px 40% 40% / 2px 2px 100% 100%;
  background: linear-gradient(180deg, #e6e7e9 0%, #c9cbce 45%, #a7a9ad 100%);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.8);
}
.groove {
  position: absolute; top: 0; left: 50%; transform: translateX(-50%);
  width: 15%; height: 45%; border-radius: 0 0 10px 10px;
  background: linear-gradient(180deg, #b4b6b9, #d3d5d8);
}
</style>
