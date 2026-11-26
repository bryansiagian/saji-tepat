<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import {
  CalendarDays, ShoppingBag, Trash2, PackageX, Download, Plus, Info, NotebookPen, Sparkles, ChevronRight, TrendingUp, TrendingDown,
  ClipboardCheck, AlertTriangle, Leaf, Check, Camera,
} from 'lucide-vue-next'
import TrendChart from '../components/TrendChart.vue'
import Sparkline from '../components/Sparkline.vue'
import EmptyState from '../components/EmptyState.vue'
import { api, errMsg } from '../api/client'
import type { RecommendationList, Summary } from '../api/types'
import { useAuth } from '../stores/auth'
import { addDays, dayLong, dayShort, idr, num, pct, METHOD_LABEL } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
const range = ref(14)
const summary = ref<Summary | null>(null)
const prev = ref<Summary | null>(null)
const plan = ref<RecommendationList | null>(null)
const loading = ref(true)
const error = ref('')

const from = computed(() => addDays(auth.today, -(range.value - 1)))
const prevTo = computed(() => addDays(from.value, -1))
const prevFrom = computed(() => addDays(prevTo.value, -(range.value - 1)))

async function load() {
  loading.value = true
  error.value = ''
  try {
    const [s, p, pv] = await Promise.all([
      api.get<Summary>(`/api/v1/reports/summary?from=${from.value}&to=${auth.today}`),
      api.get<RecommendationList>(`/api/v1/recommendations?date=${auth.today}`),
      api.get<Summary>(`/api/v1/reports/summary?from=${prevFrom.value}&to=${prevTo.value}`).catch(() => null),
    ])
    summary.value = s
    plan.value = p
    prev.value = pv
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    loading.value = false
  }
}
onMounted(load)
watch(range, load)

const t = computed(() => summary.value?.totals)
const pt = computed(() => prev.value?.totals)
const series = computed(() => summary.value?.series ?? [])
const items = computed(() => plan.value?.items ?? [])

const planTotal = computed(() => items.value.reduce((s, i) => s + (i.final_quantity ?? i.recommended ?? 0), 0))
const decided = computed(() => items.value.filter((i) => i.final_quantity !== null).length)
const pending = computed(() => items.value.filter((i) => i.final_quantity === null))
const coldItems = computed(() => items.value.filter((i) => i.method === 'cold_start'))

/** Selisih vs periode sebelumnya; null bila tidak bisa dibandingkan. */
const soldDelta = computed(() => (t.value && pt.value && pt.value.sold > 0 ? ((t.value.sold - pt.value.sold) / pt.value.sold) * 100 : null))
const wasteDelta = computed(() =>
  t.value?.waste_rate != null && pt.value?.waste_rate != null ? t.value.waste_rate - pt.value.waste_rate : null,
)

/** Komposisi porsi dari rekap yang mencatat produksi. */
const composition = computed(() => {
  if (!t.value) return null
  const wasted = t.value.wasted
  const rest = Math.max(t.value.unsold - wasted, 0)
  const sold = t.value.sold
  const total = sold + rest + wasted
  if (!total || !t.value.unsold_known) return null
  return {
    total,
    parts: [
      { key: 'sold', label: 'Terjual', value: sold, color: 'var(--c-sold)' },
      { key: 'rest', label: 'Sisa masih layak', value: rest, color: 'var(--c-unsold)' },
      { key: 'wasted', label: 'Benar-benar terbuang', value: wasted, color: 'var(--c-wasted)' },
    ].map((p) => ({ ...p, share: (p.value / total) * 100 })),
  }
})
const R = 64
const C = 2 * Math.PI * R
const arcs = computed(() => {
  if (!composition.value) return []
  let offset = 0
  return composition.value.parts.map((p) => {
    const len = (p.share / 100) * C
    const gap = p.share > 0 && p.share < 100 ? 3 : 0
    const a = { ...p, dash: `${Math.max(len - gap, 0)} ${C}`, offset: -offset }
    offset += len
    return a
  })
})

const topWaste = computed(() =>
  [...(summary.value?.per_menu ?? [])].filter((m) => m.waste_rate !== null && m.wasted_known > 0).sort((a, b) => (b.waste_rate ?? 0) - (a.waste_rate ?? 0))[0],
)
const topStockout = computed(() => [...(summary.value?.per_menu ?? [])].sort((a, b) => b.stockout_days - a.stockout_days)[0])

interface Attention { icon: object; tone: string; title: string; text: string; to: string; action: string }
const attention = computed<Attention[]>(() => {
  const out: Attention[] = []
  if (pending.value.length)
    out.push({
      icon: ClipboardCheck, tone: 'warn', title: `${pending.value.length} menu belum dikonfirmasi`,
      text: pending.value.slice(0, 3).map((i) => i.menu_name).join(', '), to: '/rencana', action: 'Konfirmasi',
    })
  if (topWaste.value && (topWaste.value.waste_rate ?? 0) >= 5)
    out.push({
      icon: AlertTriangle, tone: 'danger', title: `${topWaste.value.menu_name}: terbuang ${pct(topWaste.value.waste_rate)}`,
      text: `Tertinggi dalam ${range.value} hari terakhir`, to: '/riwayat', action: 'Lihat riwayat',
    })
  if (topStockout.value && topStockout.value.stockout_days > 0)
    out.push({
      icon: PackageX, tone: 'stockout', title: `${topStockout.value.menu_name} habis ${topStockout.value.stockout_days}×`,
      text: 'Permintaan sebenarnya mungkin lebih tinggi dari yang tercatat', to: '/rencana', action: 'Lihat rencana',
    })
  if (coldItems.value.length)
    out.push({
      icon: Info, tone: 'info', title: `${coldItems.value.length} menu datanya belum cukup`,
      text: 'Isi riwayat agar rekomendasi bisa dihitung', to: '/impor', action: 'Impor riwayat',
    })
  if (!out.length)
    out.push({ icon: Check, tone: 'ok', title: 'Semua aman hari ini', text: 'Rencana sudah dikonfirmasi dan tidak ada catatan yang mencolok.', to: '/rekap', action: 'Isi rekap' })
  return out
})

async function exportCsv() {
  try {
    await api.download(`/api/v1/reports/export.csv?from=${from.value}&to=${auth.today}`, 'rekap.csv')
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
const initials = (name: string) => name.split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div>
        <h1>Dashboard</h1>
        <p>
          {{ dayLong(auth.today) }}
          <template v-if="summary?.last_record_date"> · rekap terakhir {{ dayShort(summary.last_record_date) }}</template>
        </p>
      </div>
      <div class="row">
        <div class="seg" role="group" aria-label="Rentang waktu">
          <button v-for="r in [7, 14, 30, 60]" :key="r" :class="{ on: range === r }" @click="range = r">{{ r }} hari</button>
        </div>
        <button class="btn btn-ghost" @click="exportCsv"><Download :size="17" /> Ekspor</button>
        <RouterLink to="/rekap" class="btn btn-primary"><Plus :size="18" /> Isi rekap hari ini</RouterLink>
      </div>
    </div>

    <div v-if="error" class="alert danger">{{ error }}</div>

    <template v-if="loading && !summary">
      <div class="grid grid-4"><div v-for="i in 4" :key="i" class="skeleton" style="height: 168px" /></div>
      <div class="skeleton" style="height: 380px; margin-top: 16px" />
    </template>

    <template v-else-if="summary && t">
      <EmptyState v-if="summary.records_ever === 0" class="card" :icon="NotebookPen" title="Belum ada data penjualan"
        text="Masukkan riwayat penjualan agar SajiTepat bisa memberi rekomendasi produksi.">
        <RouterLink class="btn btn-primary" to="/impor">Impor CSV</RouterLink>
        <RouterLink class="btn btn-ghost" to="/riwayat?isi=1">Isi manual</RouterLink>
      </EmptyState>

      <template v-else>
        <!-- KPI -->
        <div class="grid grid-4 kpis">
          <article class="card kpi">
            <div class="kpi-top"><span class="icon-box" style="background: var(--brand-50); color: var(--brand)"><CalendarDays :size="18" /></span>Rencana hari ini</div>
            <div class="kpi-val">
              <div><div class="kpi-num num">{{ num(planTotal) }}</div><div class="kpi-sub">porsi · {{ items.length }} menu</div></div>
              <Sparkline :values="series.map((p) => p.produced)" color="var(--brand)" />
            </div>
            <div class="kpi-foot" :class="pending.length ? 'warn' : 'good'">
              <component :is="pending.length ? Info : Check" :size="14" />
              {{ pending.length ? `${decided} dari ${items.length} menu dikonfirmasi` : 'Semua menu dikonfirmasi' }}
            </div>
          </article>
          <article class="card kpi">
            <div class="kpi-top"><span class="icon-box" style="background: var(--brand-50); color: var(--c-sold)"><ShoppingBag :size="18" /></span>Terjual</div>
            <div class="kpi-val">
              <div><div class="kpi-num num">{{ num(t.sold) }}</div><div class="kpi-sub">porsi · terserap {{ pct(t.sell_through) }}</div></div>
              <Sparkline :values="series.map((p) => p.sold)" color="var(--c-sold)" />
            </div>
            <div class="kpi-foot" :class="soldDelta === null ? '' : soldDelta >= 0 ? 'good' : 'bad'">
              <template v-if="soldDelta !== null"><component :is="soldDelta >= 0 ? TrendingUp : TrendingDown" :size="14" /> {{ soldDelta >= 0 ? '+' : '' }}{{ num(soldDelta, 1) }}% vs {{ range }} hari sebelumnya</template>
              <template v-else><Info :size="14" /> Belum ada pembanding</template>
            </div>
          </article>
          <article class="card kpi">
            <div class="kpi-top"><span class="icon-box" style="background: var(--danger-50); color: var(--c-wasted)"><Trash2 :size="18" /></span>Benar-benar terbuang</div>
            <div class="kpi-val">
              <div>
                <div class="kpi-num num">{{ num(t.wasted) }}</div>
                <div class="kpi-sub">{{ pct(t.waste_rate) }} produksi<template v-if="t.waste_cost_idr !== null"> · ±{{ idr(t.waste_cost_idr) }}</template></div>
              </div>
              <Sparkline :values="series.map((p) => p.wasted)" color="var(--c-wasted)" />
            </div>
            <div class="kpi-foot" :class="wasteDelta === null ? '' : wasteDelta <= 0 ? 'good' : 'bad'">
              <template v-if="wasteDelta !== null"><component :is="wasteDelta <= 0 ? TrendingDown : TrendingUp" :size="14" /> {{ wasteDelta <= 0 ? 'turun' : 'naik' }} {{ num(Math.abs(wasteDelta), 1) }} poin</template>
              <template v-else><Info :size="14" /> Belum ada pembanding</template>
            </div>
          </article>
          <article class="card kpi">
            <div class="kpi-top"><span class="icon-box" style="background: var(--stockout-50); color: var(--c-stockout)"><PackageX :size="18" /></span>Stok habis</div>
            <div class="kpi-val">
              <div><div class="kpi-num num">{{ num(t.stockout_days) }}<small>×</small></div><div class="kpi-sub">menu × hari · {{ t.stockout_known }} diketahui</div></div>
              <Sparkline :values="series.map((p) => p.stockout_menus)" color="var(--c-stockout)" />
            </div>
            <div class="kpi-foot"><Info :size="14" /> Tanda permintaan lebih tinggi</div>
          </article>
        </div>

        <!-- Grafik + komposisi -->
        <div class="grid grid-3 row-gap">
          <section class="card span-2">
            <div class="card-head top">
              <div>
                <h2>Produksi harian</h2>
                <p>Porsi per hari: terjual, sisa layak, dan terbuang · {{ dayShort(summary.from) }} – {{ dayShort(summary.to) }}</p>
              </div>
              <div class="legend">
                <span><i style="background: var(--c-sold)" />Terjual</span>
                <span><i style="background: var(--c-unsold)" />Sisa layak</span>
                <span><i style="background: var(--c-wasted)" />Terbuang</span>
                <span><i class="round" style="background: var(--c-stockout)" />Stok habis</span>
              </div>
            </div>
            <TrendChart :series="summary.series" />
            <div class="chart-foot">
              <div><span>Diproduksi</span><b class="num">{{ num(t.produced) }}</b><small v-if="pt">vs {{ num(pt.produced) }}</small></div>
              <div><span>Terjual</span><b class="num" style="color: var(--c-sold)">{{ num(t.sold) }}</b><small v-if="pt">vs {{ num(pt.sold) }}</small></div>
              <div><span>Terbuang</span><b class="num" style="color: var(--c-wasted)">{{ num(t.wasted) }}</b><small v-if="pt">vs {{ num(pt.wasted) }}</small></div>
              <div><span>Perkiraan omzet</span><b class="num">{{ idr(t.revenue_idr) }}</b></div>
            </div>
          </section>

          <section class="card donut-card">
            <div class="card-head"><div><h2>Ke mana porsi pergi?</h2><p>{{ range }} hari · dari rekap yang mencatat produksi</p></div></div>
            <template v-if="composition">
              <div class="donut">
                <svg viewBox="0 0 160 160" width="168" height="168">
                  <circle cx="80" cy="80" :r="R" fill="none" stroke="var(--line-2)" stroke-width="18" />
                  <circle v-for="a in arcs" :key="a.key" cx="80" cy="80" :r="R" fill="none" :stroke="a.color" stroke-width="18"
                    :stroke-dasharray="a.dash" :stroke-dashoffset="a.offset" transform="rotate(-90 80 80)" />
                </svg>
                <div class="donut-c"><b class="num">{{ pct(composition.parts[0].share) }}</b><span>terjual</span></div>
              </div>
              <ul class="legend-list">
                <li v-for="p in composition.parts" :key="p.key">
                  <i :style="{ background: p.color }" /><span>{{ p.label }}</span><b class="num">{{ num(p.value) }}</b><small class="num">{{ pct(p.share) }}</small>
                </li>
              </ul>
            </template>
            <p v-else class="muted small">Belum ada rekap yang mencatat jumlah produksi pada periode ini.</p>
            <div class="note"><Leaf :size="15" /> Sisa layak dan terbuang dicatat terpisah — tidak semua yang tidak terjual dianggap terbuang.</div>
          </section>
        </div>

        <!-- Rencana + perhatian -->
        <div class="grid grid-3 row-gap">
          <section class="card pad-0 span-2">
            <div class="card-head pad">
              <div><h2>Rencana produksi · {{ dayLong(auth.today) }}</h2><p>Rekomendasi dari riwayat penjualan dengan pola hari yang sama</p></div>
              <div class="row">
                <span class="badge green"><Check :size="12" /> {{ decided }} dikonfirmasi</span>
                <span v-if="pending.length" class="badge amber"><span class="dot" style="background: var(--warn); width: 6px; height: 6px" /> {{ pending.length }} menunggu</span>
              </div>
            </div>
            <div class="table-wrap">
              <table class="table plan-table">
                <thead>
                  <tr><th>Menu</th><th class="r">Rata-rata</th><th class="r">Rekomendasi</th><th class="r">Rencana final</th><th>Status</th></tr>
                </thead>
                <tbody>
                  <tr v-for="(it, i) in items" :key="it.id">
                    <td>
                      <div class="menu-cell">
                        <span class="av" :class="i % 2 ? 'g' : 'o'">{{ initials(it.menu_name) }}</span>
                        <div>
                          <b>{{ it.menu_name }}</b>
                          <div v-if="it.overridden && it.override_reason" class="sub o">Diubah: {{ it.override_reason }}</div>
                          <div v-else class="sub">{{ METHOD_LABEL[it.method] || it.method }}</div>
                        </div>
                      </div>
                    </td>
                    <td class="r num muted">{{ it.rationale.mean !== null ? num(Math.round(it.rationale.mean)) : "—" }}</td>
                    <td class="r num"><span class="rec"><Sparkles :size="13" /> {{ it.recommended ?? '—' }}</span></td>
                    <td class="r num"><span class="final" :class="{ empty: it.final_quantity === null }">{{ it.final_quantity ?? '—' }}</span></td>
                    <td>
                      <span v-if="it.final_quantity !== null" class="badge green">{{ it.overridden ? 'Diubah' : 'Dikonfirmasi' }}</span>
                      <span v-else-if="it.method === 'cold_start'" class="badge orange">Isi manual</span>
                      <span v-else class="badge amber">Menunggu</span>
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
            <div class="table-foot">
              <span>Total rencana <b class="num">{{ num(planTotal) }} porsi</b></span>
              <RouterLink to="/rencana" class="link">Buka rencana lengkap <ChevronRight :size="16" /></RouterLink>
            </div>
          </section>

          <section class="card attn">
            <div class="card-head"><div><h2>Perlu perhatian</h2><p>{{ attention.length }} hal untuk hari ini</p></div></div>
            <RouterLink v-for="a in attention" :key="a.title" :to="a.to" class="attn-item">
              <span class="icon-box" :class="'t-' + a.tone"><component :is="a.icon" :size="18" /></span>
              <span class="attn-t">
                <b>{{ a.title }}</b>
                <small>{{ a.text }}</small>
                <em>{{ a.action }} <ChevronRight :size="14" /></em>
              </span>
            </RouterLink>
            <div class="scan-tip">
              <Camera :size="16" />
              <span>Masih mencatat di buku? Foto halamannya lewat aplikasi Android.</span>
            </div>
          </section>
        </div>

        <!-- Per menu -->
        <section class="card pad-0">
          <div class="card-head pad"><div><h2>Per menu</h2><p>{{ dayLong(summary.from) }} – {{ dayLong(summary.to) }}</p></div></div>
          <div class="table-wrap">
            <table class="table">
              <thead>
                <tr>
                  <th>Menu</th><th class="r">Terjual</th><th class="r">Diproduksi</th><th class="r">Tidak terjual</th>
                  <th class="r">Terbuang</th><th class="r">% terbuang</th><th class="r">Stok habis</th><th class="r">Biaya terbuang</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="m in summary.per_menu" :key="m.menu_id" :class="{ hot: topWaste && m.menu_id === topWaste.menu_id && (m.waste_rate ?? 0) >= 5 }">
                  <td><b>{{ m.menu_name }}</b> <span v-if="!m.active" class="badge">nonaktif</span></td>
                  <td class="r num">{{ num(m.sold) }}</td>
                  <td class="r num">{{ m.produced_known ? num(m.produced) : '—' }}<div v-if="m.produced_known && m.produced_known < m.sold_known" class="part">dari {{ m.produced_known }} hari</div></td>
                  <td class="r num">{{ m.unsold_known ? num(m.unsold) : '—' }}</td>
                  <td class="r num" style="color: var(--c-wasted); font-weight: 700">{{ m.wasted_known ? num(m.wasted) : '—' }}</td>
                  <td class="r num">{{ pct(m.waste_rate) }}</td>
                  <td class="r num" :style="m.stockout_days >= 3 ? 'color: var(--c-stockout); font-weight: 700' : ''">{{ m.stockout_days }}</td>
                  <td class="r num">{{ idr(m.waste_cost_idr) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
          <div class="foot-note"><Info :size="14" /> “—” berarti tidak tercatat (bukan nol). Persentase terbuang hanya dari rekap yang memiliki angka produksi.</div>
        </section>
      </template>
    </template>
  </div>
</template>

<style scoped>
.seg { display: inline-flex; background: var(--line); border-radius: 12px; padding: 4px; gap: 2px; }
.seg button { border: 0; background: transparent; font: inherit; font-size: 0.82rem; font-weight: 700; color: var(--muted); padding: 7px 12px; border-radius: 9px; cursor: pointer; }
.seg button.on { background: var(--surface); color: var(--ink); box-shadow: var(--shadow-sm); }
.kpis { margin-bottom: 16px; }
.kpi { display: flex; flex-direction: column; gap: 14px; }
.kpi-top { display: flex; align-items: center; gap: 10px; font-size: 0.88rem; font-weight: 650; color: var(--ink-2); }
.kpi-val { display: flex; align-items: flex-end; justify-content: space-between; gap: 8px; }
.kpi-num { font-size: 2rem; font-weight: 800; letter-spacing: -0.04em; line-height: 1.1; }
.kpi-num small { font-size: 1.1rem; color: var(--muted); margin-left: 2px; }
.kpi-sub { font-size: 0.78rem; color: var(--muted); margin-top: 2px; }
.kpi-foot { display: flex; align-items: center; gap: 6px; padding-top: 12px; border-top: 1px solid var(--line); font-size: 0.78rem; font-weight: 700; color: var(--muted); }
.kpi-foot.good { color: var(--brand); }
.kpi-foot.bad { color: var(--danger); }
.kpi-foot.warn { color: var(--warn); }
.row-gap { margin-bottom: 16px; }
.card-head.top { align-items: flex-start; flex-wrap: wrap; }
.legend { display: flex; gap: 14px; flex-wrap: wrap; font-size: 0.78rem; color: var(--ink-2); font-weight: 550; }
.legend span { display: inline-flex; align-items: center; gap: 6px; }
.legend i { width: 9px; height: 9px; border-radius: 3px; display: inline-block; }
.legend i.round { border-radius: 50%; }
.chart-foot { display: grid; grid-template-columns: repeat(4, 1fr); gap: 16px; margin-top: 16px; padding-top: 16px; border-top: 1px solid var(--line); }
.chart-foot div { display: flex; flex-direction: column; }
.chart-foot span { font-size: 0.75rem; color: var(--muted); }
.chart-foot b { font-size: 1.15rem; font-weight: 800; letter-spacing: -0.02em; }
.chart-foot small { font-size: 0.72rem; color: var(--muted); }
.donut-card { display: flex; flex-direction: column; }
.donut { position: relative; display: grid; place-items: center; margin: 4px 0 18px; }
.donut-c { position: absolute; inset: 0; display: grid; place-content: center; text-align: center; }
.donut-c b { font-size: 1.45rem; font-weight: 800; letter-spacing: -0.03em; }
.donut-c span { font-size: 0.75rem; color: var(--muted); }
.legend-list { list-style: none; margin: 0; padding: 0; display: grid; gap: 12px; }
.legend-list li { display: grid; grid-template-columns: 10px 1fr auto 48px; align-items: center; gap: 10px; font-size: 0.86rem; }
.legend-list i { width: 10px; height: 10px; border-radius: 50%; }
.legend-list span { color: var(--ink-2); }
.legend-list b { font-weight: 750; }
.legend-list small { text-align: right; color: var(--muted); font-weight: 700; }
.note { margin-top: auto; display: flex; gap: 8px; align-items: flex-start; padding: 10px 12px; border-radius: 12px; background: var(--surface-2); font-size: 0.78rem; color: var(--ink-2); line-height: 1.45; }
.donut-card .legend-list { margin-bottom: 16px; }
.note svg { color: var(--brand); flex: none; margin-top: 1px; }
.pad { padding: 20px 22px 14px; flex-wrap: wrap; }
.menu-cell { display: flex; align-items: center; gap: 12px; }
.av { width: 36px; height: 36px; border-radius: 10px; display: grid; place-items: center; font-size: 0.75rem; font-weight: 800; flex: none; }
.av.o { background: var(--accent-50); color: var(--accent-700); }
.av.g { background: var(--brand-50); color: var(--brand); }
.sub { font-size: 0.76rem; color: var(--muted); }
.sub.o { color: var(--accent-700); }
.rec { display: inline-flex; align-items: center; gap: 5px; font-weight: 750; }
.rec svg { color: var(--accent); }
.final { display: inline-grid; place-items: center; min-width: 60px; height: 32px; border-radius: 9px; background: var(--surface-2); border: 1px solid var(--line); font-weight: 800; }
.final.empty { background: var(--surface); border: 1px dashed var(--line-strong); color: var(--muted); }
.plan-table td { padding-top: 12px; padding-bottom: 12px; }
.table-foot { display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 14px 22px; border-top: 1px solid var(--line-2); font-size: 0.86rem; color: var(--ink-2); }
.link { display: inline-flex; align-items: center; gap: 2px; font-weight: 700; }
.attn { display: flex; flex-direction: column; gap: 10px; }
.attn .card-head { margin-bottom: 4px; }
.attn-item { display: flex; gap: 12px; padding: 14px; border-radius: 14px; border: 1px solid var(--line); text-decoration: none !important; color: inherit; transition: border-color 0.15s, background 0.15s; }
.attn-item:hover { border-color: var(--line-strong); background: var(--surface-2); }
.attn-t { display: flex; flex-direction: column; gap: 2px; min-width: 0; }
.attn-t b { font-size: 0.88rem; }
.attn-t small { font-size: 0.78rem; color: var(--muted); }
.attn-t em { font-style: normal; font-size: 0.78rem; font-weight: 750; color: var(--brand); display: inline-flex; align-items: center; gap: 2px; margin-top: 4px; }
.t-warn { background: var(--warn-50); color: var(--warn); }
.t-danger { background: var(--danger-50); color: var(--danger); }
.t-stockout { background: var(--stockout-50); color: var(--c-stockout); }
.t-info { background: var(--info-50); color: var(--info); }
.t-ok { background: var(--brand-50); color: var(--brand); }
.scan-tip { margin-top: auto; display: flex; gap: 8px; align-items: center; padding: 12px 14px; border-radius: 14px; background: var(--accent-50); border: 1px solid var(--accent-100); color: var(--accent-700); font-size: 0.8rem; font-weight: 600; }
.scan-tip svg { flex: none; }
tr.hot td { background: var(--danger-50); }
.part { font-size: 0.7rem; color: var(--muted); font-weight: 500; }
.foot-note { display: flex; gap: 6px; align-items: center; padding: 12px 22px; font-size: 0.8rem; color: var(--muted); border-top: 1px solid var(--line-2); }
@media (max-width: 1100px) {
  .chart-foot { grid-template-columns: repeat(2, 1fr); }
}
@media (max-width: 520px) {
  .kpi-num { font-size: 1.5rem; }
  .kpi :deep(.spark) { display: none; }
}
</style>
