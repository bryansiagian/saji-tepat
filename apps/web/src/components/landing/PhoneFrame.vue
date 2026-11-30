<script setup lang="ts">
/**
 * Bingkai HP Android layar penuh bergaya flagship (sudut tegas, tepi rata, kamera punch-hole),
 * rasio layar ±19,5:9. Tanpa merek apa pun. Isi layar dimasukkan lewat slot.
 */
withDefaults(defineProps<{ width?: number; time?: string; raw?: boolean }>(), { width: 290, time: '07.30', raw: false })
</script>

<template>
  <div class="phone" :style="{ '--w': width + 'px' }" role="img" aria-label="Mockup aplikasi SajiTepat di ponsel Android">
    <span class="side vol" aria-hidden="true" />
    <span class="side pwr" aria-hidden="true" />
    <div class="screen">
      <div v-if="!raw" class="status" aria-hidden="true">
        <span>{{ time }}</span>
        <i class="cam" />
        <span class="sys"><b /><b /><b /><em /></span>
      </div>
      <div class="content"><slot /></div>
      <div v-if="!raw" class="home" aria-hidden="true" />
    </div>
  </div>
</template>

<style scoped>
.phone {
  --w: 290px;
  position: relative;
  width: var(--w);
  aspect-ratio: 9 / 19.5;
  padding: calc(var(--w) * 0.028);
  border-radius: calc(var(--w) * 0.075);
  background: linear-gradient(145deg, #5d5f63 0%, #2b2d31 22%, #1a1b1e 50%, #2b2d31 78%, #6a6c70 100%);
  box-shadow:
    inset 0 0 0 1.5px rgba(255, 255, 255, 0.18),
    inset 0 0 0 4px #0c0d0f,
    0 40px 80px -30px rgba(15, 33, 25, 0.55),
    0 18px 30px -18px rgba(15, 33, 25, 0.4);
  flex: none;
}
/* Tombol fisik di sisi kanan (sengaja bukan .btn agar tidak terkena gaya tombol global). */
.side { position: absolute; right: -2.5px; width: 2.5px; border-radius: 0 2px 2px 0; background: linear-gradient(90deg, #2b2d31, #6a6c70); }
.vol { top: 17%; height: 11%; }
.pwr { top: 31%; height: 6%; }
.screen {
  position: relative;
  height: 100%;
  border-radius: calc(var(--w) * 0.05);
  overflow: hidden;
  background: #f7f4ee;
  display: flex;
  flex-direction: column;
}
.status {
  display: flex; align-items: center; justify-content: space-between;
  padding: calc(var(--w) * 0.03) calc(var(--w) * 0.06) calc(var(--w) * 0.012);
  font-size: calc(var(--w) * 0.038); font-weight: 700; color: #18231e; flex: none;
}
.cam { width: calc(var(--w) * 0.04); height: calc(var(--w) * 0.04); border-radius: 50%; background: radial-gradient(circle at 35% 35%, #3b4a5a, #050607 60%); }
.sys { display: inline-flex; align-items: flex-end; gap: 1.5px; }
.sys b { width: 2.5px; background: #18231e; border-radius: 1px; }
.sys b:nth-child(1) { height: 4px; } .sys b:nth-child(2) { height: 6px; } .sys b:nth-child(3) { height: 8px; }
.sys em { width: calc(var(--w) * 0.06); height: calc(var(--w) * 0.03); margin-left: 4px; border: 1.5px solid #18231e; border-radius: 3px; position: relative; }
.sys em::after { content: ''; position: absolute; inset: 1px 30% 1px 1px; background: #18231e; border-radius: 1px; }
.content { flex: 1; min-height: 0; overflow: hidden; position: relative; font-size: calc(var(--w) * 0.04); }
.home { width: 34%; height: 4px; border-radius: 4px; background: rgba(24, 35, 30, 0.75); margin: 6px auto 7px; flex: none; }
</style>
