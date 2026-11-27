<script setup lang="ts">
/** Layar contoh "Smart Ledger Scan": foto buku catatan dipindai, lalu baris hasilnya ditinjau. */
const lines = ['NG  35 / habis', 'AG  40 → 38', 'Es teh 80 → 74', 'Gorengan 60 → 52']
const rows = [
  { n: 'Nasi Goreng', v: '35 terjual · habis', ok: true },
  { n: 'Ayam Geprek', v: '38 dari 40', ok: true },
  { n: 'Es Teh Manis', v: '74 dari 80', ok: false },
]
</script>

<template>
  <div class="scr">
    <b class="t">Scan Buku Catatan</b>
    <small class="muted">Foto halaman, AI membaca, kamu periksa.</small>
    <div class="photo">
      <div class="paper">
        <em class="date">Jumat 27/11</em>
        <span v-for="l in lines" :key="l" class="hw">{{ l }}</span>
      </div>
      <i class="beam" aria-hidden="true" />
      <span class="sbadge">Membaca tulisan…</span>
    </div>
    <div class="list">
      <div class="lh"><b>Hasil terbaca</b><small>3 baris</small></div>
      <div v-for="r in rows" :key="r.n" class="item">
        <span class="sdot" :class="{ warn: !r.ok }" />
        <div><b>{{ r.n }}</b><small>{{ r.v }}</small></div>
        <span class="st" :class="{ warn: !r.ok }">{{ r.ok ? 'Cocok' : 'Cek lagi' }}</span>
      </div>
    </div>
    <span class="save">Periksa & simpan</span>
  </div>
</template>

<style scoped>
.scr { height: 100%; display: flex; flex-direction: column; padding: 0.4em 1.1em 1em; gap: 0.6em; color: var(--ink); }
.t { font-size: 1.55em; font-weight: 800; letter-spacing: -0.03em; line-height: 1.15; }
.scr > small { font-size: 0.8em; margin-top: -0.4em; }
.photo { position: relative; border-radius: 1.1em; overflow: hidden; background: #3b3a36; padding: 0.9em; height: 12.5em; }
.paper {
  height: 100%; border-radius: 0.4em; transform: rotate(-2deg); padding: 0.6em 0.8em;
  background: repeating-linear-gradient(#fffdf6 0 1.55em, #c9dbe8 1.55em calc(1.55em + 1px));
  display: flex; flex-direction: column; box-shadow: 0 6px 14px rgba(0, 0, 0, 0.35);
}
.hw { font-family: 'Segoe Print', 'Comic Sans MS', cursive; color: #22385e; font-size: 0.9em; line-height: 1.72em; }
.date { font-family: 'Segoe Print', 'Comic Sans MS', cursive; font-style: normal; color: #9b2f2f; font-size: 0.78em; }
.beam { position: absolute; left: 0; right: 0; height: 2.4em; top: 0; background: linear-gradient(180deg, transparent, rgba(232, 116, 59, 0.45), transparent); border-bottom: 2px solid var(--accent); animation: scan 2.6s ease-in-out infinite; }
.sbadge { position: absolute; left: 50%; bottom: 0.6em; transform: translateX(-50%); background: rgba(24, 35, 30, 0.82); color: #fff; font-size: 0.7em; font-weight: 700; padding: 0.3em 0.8em; border-radius: 99px; white-space: nowrap; }
@keyframes scan { 0%, 100% { transform: translateY(-1.2em); } 50% { transform: translateY(10.6em); } }
@media (prefers-reduced-motion: reduce) { .beam { animation: none; top: 45%; } }
.list { background: #fff; border: 1px solid var(--line); border-radius: 1.1em; padding: 0.6em 0.7em; display: flex; flex-direction: column; gap: 0.45em; }
.lh { display: flex; justify-content: space-between; align-items: baseline; font-size: 0.85em; }
.lh small { color: var(--muted); font-size: 0.85em; }
.item { display: flex; align-items: center; gap: 0.55em; }
.item div { flex: 1; display: flex; flex-direction: column; line-height: 1.25; }
.item b { font-size: 0.85em; } .item small { font-size: 0.7em; color: var(--muted); }
.sdot { width: 0.55em; height: 0.55em; border-radius: 50%; background: var(--brand); }
.st { font-size: 0.66em; font-weight: 700; padding: 0.2em 0.6em; border-radius: 99px; background: var(--brand-50); color: var(--brand-700); }
.sdot.warn { background: var(--warn); }
.st.warn { background: var(--warn-50); color: #8f5d0f; }
.save { margin-top: auto; text-align: center; background: var(--brand); color: #fff; font-weight: 700; padding: 0.8em; border-radius: 0.9em; font-size: 0.9em; }
</style>
