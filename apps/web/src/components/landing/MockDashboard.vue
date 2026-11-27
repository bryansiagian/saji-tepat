<script setup lang="ts">
import { LayoutGrid, CalendarDays, ClipboardCheck, History, UtensilsCrossed, Upload } from 'lucide-vue-next'

/** Tampilan contoh dashboard web penjual (data ilustrasi, bukan data pengguna nyata). */
const nav = [
  { i: LayoutGrid, l: 'Dashboard', on: true }, { i: CalendarDays, l: 'Rencana Produksi' }, { i: ClipboardCheck, l: 'Rekap Harian' },
  { i: History, l: 'Riwayat' }, { i: UtensilsCrossed, l: 'Menu' }, { i: Upload, l: 'Impor CSV' },
]
const stats = [
  { l: 'Diproduksi', v: '2.140', u: 'porsi', c: 'var(--c-produced)' },
  { l: 'Terjual', v: '1.986', u: 'porsi', c: 'var(--c-sold)' },
  { l: 'Terbuang', v: '41', u: 'porsi · 1,9%', c: 'var(--c-wasted)' },
  { l: 'Nilai terbuang', v: 'Rp 287rb', u: 'biaya bahan', c: 'var(--accent)' },
]
// 14 hari: diproduksi vs terjual
const series = [150, 148, 162, 155, 170, 120, 0, 152, 150, 158, 160, 168, 118, 0].map((p, i) => ({
  p, s: p ? p - [6, 9, 4, 8, 5, 10, 0, 7, 3, 6, 5, 4, 9, 0][i] : 0,
}))
const max = 180
const menus = [
  { n: 'Ayam Geprek', k: 'Makanan', s: 548, w: 0.8 }, { n: 'Nasi Goreng', k: 'Makanan', s: 492, w: 1.6 },
  { n: 'Es Teh Manis', k: 'Minuman', s: 701, w: 2.4 }, { n: 'Gorengan', k: 'Camilan', s: 245, w: 3.1 },
]
</script>

<template>
  <div class="dash">
    <aside>
      <div class="brand"><img src="/logo.png" alt="" /> <span>Saji<b>Tepat</b></span></div>
      <div class="store"><b>Kantin Saji Tepat</b><small>Pemilik</small></div>
      <span v-for="n in nav" :key="n.l" class="nv" :class="{ on: n.on }"><component :is="n.i" :size="14" /> {{ n.l }}</span>
    </aside>
    <main>
      <div class="top">
        <div><h3>Halo, selamat pagi 👋</h3><small>Ringkasan 14 hari terakhir</small></div>
        <span class="range">14 hari ▾</span>
      </div>
      <div class="stats">
        <div v-for="s in stats" :key="s.l" class="st"><small><i :style="{ background: s.c }" />{{ s.l }}</small><b>{{ s.v }}</b><em>{{ s.u }}</em></div>
      </div>
      <div class="dgrid">
        <div class="panel chart">
          <div class="ph"><b>Produksi vs penjualan</b><span class="lg"><i class="p" />Diproduksi <i class="s" />Terjual</span></div>
          <svg viewBox="0 0 280 110" preserveAspectRatio="none" aria-hidden="true">
            <line v-for="g in 4" :key="g" x1="0" x2="280" :y1="g * 25" :y2="g * 25" stroke="#efe9df" stroke-width="0.6" />
            <g v-for="(d, i) in series" :key="i">
              <rect v-if="d.p" :x="i * 20 + 3" :y="100 - (d.p / max) * 100" width="7" :height="(d.p / max) * 100" rx="1.5" fill="#55799c" opacity="0.85" />
              <rect v-if="d.p" :x="i * 20 + 10.5" :y="100 - (d.s / max) * 100" width="7" :height="(d.s / max) * 100" rx="1.5" fill="#1e7a4e" />
              <text v-else :x="i * 20 + 10" y="96" font-size="6" fill="#a7aea9" text-anchor="middle">libur</text>
            </g>
          </svg>
        </div>
        <div class="panel tbl">
          <div class="ph"><b>Per menu</b><small>terjual · terbuang</small></div>
          <div v-for="m in menus" :key="m.n" class="mr">
            <div><b>{{ m.n }}</b><small>{{ m.k }}</small></div>
            <span class="num">{{ m.s }}</span>
            <span class="w" :class="{ hi: m.w > 2 }">{{ m.w.toLocaleString('id-ID') }}%</span>
          </div>
        </div>
      </div>
      <div class="hint">Rencana besok sudah siap: <b>4 menu · 212 porsi</b> <span>Lihat rencana →</span></div>
    </main>
  </div>
</template>

<style scoped>
.dash { display: grid; grid-template-columns: 170px 1fr; min-height: 380px; font-size: 12px; color: var(--ink); }
aside { background: #fff; border-right: 1px solid var(--line); padding: 14px 10px; display: flex; flex-direction: column; gap: 3px; }
.brand { display: flex; align-items: center; gap: 6px; font-weight: 650; font-size: 13px; margin: 0 4px 10px; }
.brand img { width: 22px; height: 22px; }
.brand b { color: var(--brand); font-weight: 800; }
.store { background: var(--surface-2); border: 1px solid var(--line); border-radius: 10px; padding: 7px 9px; display: flex; flex-direction: column; margin-bottom: 8px; }
.store small { color: var(--muted); font-size: 10px; }
.nv { display: flex; align-items: center; gap: 7px; padding: 7px 9px; border-radius: 9px; color: var(--ink-2); font-weight: 600; }
.nv.on { background: var(--brand-50); color: var(--brand); }
main { padding: 16px 18px; display: flex; flex-direction: column; gap: 12px; min-width: 0; }
.top { display: flex; justify-content: space-between; align-items: flex-start; }
.top h3 { font-size: 15px; } .top small { color: var(--muted); }
.range { border: 1px solid var(--line); background: #fff; border-radius: 8px; padding: 4px 9px; color: var(--ink-2); font-weight: 600; }
.stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; }
.st { background: #fff; border: 1px solid var(--line); border-radius: 12px; padding: 9px 11px; display: flex; flex-direction: column; }
.st small { display: flex; align-items: center; gap: 5px; color: var(--muted); font-weight: 600; font-size: 10.5px; }
.st small i { width: 7px; height: 7px; border-radius: 50%; }
.st b { font-size: 17px; letter-spacing: -0.03em; }
.st em { font-style: normal; font-size: 10px; color: var(--muted); }
.dgrid { display: grid; grid-template-columns: 1.5fr 1fr; gap: 10px; }
.panel { background: #fff; border: 1px solid var(--line); border-radius: 12px; padding: 10px 12px; }
.ph { display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px; }
.ph small, .lg { color: var(--muted); font-size: 10px; display: inline-flex; align-items: center; gap: 4px; }
.lg i { width: 7px; height: 7px; border-radius: 2px; margin-left: 4px; }
.lg .p { background: #55799c; } .lg .s { background: #1e7a4e; }
.chart svg { width: 100%; height: 150px; display: block; }
.mr { display: grid; grid-template-columns: 1fr auto 44px; gap: 8px; align-items: center; padding: 6px 0; border-top: 1px solid var(--line-2); }
.mr div { display: flex; flex-direction: column; line-height: 1.2; }
.mr small { color: var(--muted); font-size: 10px; }
.w { text-align: right; font-weight: 700; color: var(--brand); }
.w.hi { color: var(--danger); }
.hint { background: var(--brand-700); color: #fff; border-radius: 12px; padding: 10px 14px; display: flex; gap: 6px; align-items: center; }
.hint span { margin-left: auto; color: var(--accent-100); font-weight: 700; }
@media (max-width: 720px) {
  .dash { grid-template-columns: 1fr; }
  aside { display: none; }
  .stats { grid-template-columns: repeat(2, 1fr); }
  .dgrid { grid-template-columns: 1fr; }
}
</style>
