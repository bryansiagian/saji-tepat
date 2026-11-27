<script setup lang="ts">
/** Layar contoh "Rekap Harian" (data ilustrasi). */
const rows = [
  { n: 'Ayam Geprek', p: 40, s: 38, w: 1, c: 'o' },
  { n: 'Nasi Goreng', p: 35, s: 35, w: 0, c: 'g', out: true },
  { n: 'Es Teh Manis', p: 80, s: 74, w: 3, c: 'o' },
]
</script>

<template>
  <div class="scr">
    <b class="t">Rekap Harian</b>
    <small class="muted">Jumat, 27 November · catat hasil hari ini</small>
    <div class="sum">
      <div><small>Diproduksi</small><b>155</b></div>
      <div><small>Terjual</small><b class="g">147</b></div>
      <div><small>Terbuang</small><b class="r">4</b></div>
    </div>
    <div v-for="r in rows" :key="r.n" class="rrow">
      <div class="rh"><span class="av" :class="r.c">{{ r.n.split(' ').map((w) => w[0]).join('').slice(0, 2) }}</span><b>{{ r.n }}</b><span v-if="r.out" class="tag">Habis</span></div>
      <div class="cols">
        <div><small>Produksi</small><span class="st"><i>−</i>{{ r.p }}<i>+</i></span></div>
        <div><small>Terjual</small><span class="st"><i>−</i>{{ r.s }}<i>+</i></span></div>
        <div><small>Terbuang</small><span class="st"><i>−</i>{{ r.w }}<i>+</i></span></div>
      </div>
    </div>
    <span class="save">Simpan rekap</span>
  </div>
</template>

<style scoped>
.scr { height: 100%; display: flex; flex-direction: column; padding: 0.4em 1.1em 1em; gap: 0.6em; color: var(--ink); }
.t { font-size: 1.55em; font-weight: 800; letter-spacing: -0.03em; line-height: 1.15; }
.scr > small { font-size: 0.8em; margin-top: -0.4em; }
.sum { display: grid; grid-template-columns: repeat(3, 1fr); gap: 0.4em; }
.sum div { background: #fff; border: 1px solid var(--line); border-radius: 0.9em; padding: 0.55em 0.6em; display: flex; flex-direction: column; }
.sum small { font-size: 0.7em; color: var(--muted); font-weight: 600; }
.sum b { font-size: 1.35em; letter-spacing: -0.03em; }
.g { color: var(--c-sold); } .r { color: var(--c-wasted); }
.rrow { background: #fff; border: 1px solid var(--line); border-radius: 1.1em; padding: 0.7em; display: flex; flex-direction: column; gap: 0.55em; }
.rh { display: flex; align-items: center; gap: 0.5em; font-size: 0.95em; }
.av { width: 2em; height: 2em; border-radius: 0.65em; display: grid; place-items: center; font-size: 0.75em; font-weight: 800; }
.av.o { background: var(--accent-50); color: var(--accent-700); } .av.g { background: var(--brand-50); color: var(--brand); }
.tag { margin-left: auto; font-size: 0.72em; font-weight: 700; color: #6b42a6; background: var(--stockout-50); padding: 0.2em 0.6em; border-radius: 99px; }
.cols { display: grid; grid-template-columns: repeat(3, 1fr); gap: 0.35em; }
.cols div { display: flex; flex-direction: column; gap: 0.2em; }
.cols small { font-size: 0.66em; color: var(--muted); font-weight: 600; }
.st { display: flex; align-items: center; justify-content: space-between; font-weight: 800; font-size: 0.92em; background: var(--surface-2); border: 1px solid var(--line); border-radius: 0.7em; padding: 0.2em; }
.st i { font-style: normal; width: 1.5em; height: 1.5em; border-radius: 0.5em; display: grid; place-items: center; background: #fff; color: var(--brand); font-size: 0.9em; border: 1px solid var(--line); }
.save { margin-top: auto; text-align: center; background: var(--brand); color: #fff; font-weight: 700; padding: 0.8em; border-radius: 0.9em; font-size: 0.9em; }
</style>
