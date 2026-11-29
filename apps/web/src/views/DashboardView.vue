<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { Download, Plus, NotebookPen, ChevronRight, ChevronDown, ClipboardCheck, AlertTriangle, PackageX, Check } from 'lucide-vue-next'
import TrendChart from '../components/TrendChart.vue'
import EmptyState from '../components/EmptyState.vue'
import HelpTip from '../components/HelpTip.vue'
import { api, errMsg } from '../api/client'
import type { RecommendationList, Summary } from '../api/types'
import { useAuth } from '../stores/auth'
import { addDays, dayLong, idr, num, pct } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
const range = ref(14)
const summary = ref<Summary | null>(null)
const prev = ref<Summary | null>(null)
const plan = ref<RecommendationList | null>(null)
const loading = ref(true)
const error = ref('')
const showMenus = ref(false)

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
const items = computed(() => plan.value?.items ?? [])
const planTotal = computed(() => items.value.reduce((s, i) => s + (i.final_quantity ?? i.recommended ?? 0), 0))
const decided = computed(() => items.value.filter((i) => i.final_quantity !== null).length)
const pending = computed(() => items.value.filter((i) => i.final_quantity === null))

const soldDelta = computed(() => (t.value && pt.value && pt.value.sold > 0 ? ((t.value.sold - pt.value.sold) / pt.value.sold) * 100 : null))
const wasteDelta = computed(() => (t.value?.waste_rate != null && pt.value?.waste_rate != null ? t.value.waste_rate - pt.value.waste_rate : null))

const topWaste = computed(() =>
  [...(summary.value?.per_menu ?? [])].filter((m) => m.waste_rate !== null && m.wasted_known > 0).sort((a, b) => (b.waste_rate ?? 0) - (a.waste_rate ?? 0))[0],
)
const topStockout = computed(() => [...(summary.value?.per_menu ?? [])].sort((a, b) => b.stockout_days - a.stockout_days)[0])

/** Paling banyak 3 hal yang benar-benar perlu ditindaklanjuti. */
const attention = computed(() => {
  const out: { icon: object; tone: string; title: string; to: string }[] = []
  if (pending.value.length) out.push({ icon: ClipboardCheck, tone: 'warn', title: `${pending.value.length} menu belum dikonfirmasi`, to: '/rencana' })
  if (topWaste.value && (topWaste.value.waste_rate ?? 0) >= 5)
    out.push({ icon: AlertTriangle, tone: 'danger', title: `${topWaste.value.menu_name} terbuang ${pct(topWaste.value.waste_rate)}`, to: '/riwayat' })
  if (topStockout.value && topStockout.value.stockout_days >= 2)
    out.push({ icon: PackageX, tone: 'stockout', title: `${topStockout.value.menu_name} habis ${topStockout.value.stockout_days}×`, to: '/rencana' })
  return out.slice(0, 3)
})

async function exportExcel() {
  try {
    await api.download(`/api/v1/reports/export.xlsx?from=${from.value}&to=${auth.today}`, 'rekap.xlsx')
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div>
        <div class="title-help">
          <h1>Dashboard</h1>
          <HelpTip
            title="Tentang Dashboard"
            :items="[
              { label: 'Rencana hari ini', text: 'Total porsi yang disarankan atau sudah dikonfirmasi untuk hari ini.' },
              { label: 'Terjual & Terbuang', text: 'Persentase terbuang dihitung dari porsi terbuang dibagi total diproduksi pada catatan yang lengkap.' },
              { label: 'Stok habis', text: 'Jumlah kejadian menu habis sebelum jam jual selesai.' },
              { label: 'Tanda —', text: 'Berarti data tidak tercatat atau belum diketahui, bukan angka nol.' },
            ]"
          />
        </div>
        <p>{{ dayLong(auth.today) }}</p>
      </div>
      <div class="row">
        <div class="seg" role="group" aria-label="Rentang waktu">
          <button v-for="r in [7, 14, 30]" :key="r" :class="{ on: range === r }" @click="range = r">{{ r }} hari</button>
        </div>
        <button class="btn btn-ghost btn-icon" title="Ekspor Excel" aria-label="Ekspor Excel" @click="exportExcel"><Download :size="18" /></button>
        <RouterLink to="/rekap" class="btn btn-primary"><Plus :size="18" /> Isi rekap</RouterLink>
      </div>
    </div>

    <div v-if="error" class="alert danger">{{ error }}</div>

    <template v-if="loading && !summary">
      <div class="grid grid-4"><div v-for="i in 4" :key="i" class="skeleton" style="height: 112px" /></div>
      <div class="skeleton" style="height: 360px; margin-top: 20px" />
    </template>

    <template v-else-if="summary && t">
      <EmptyState v-if="summary.records_ever === 0" class="card" :icon="NotebookPen" title="Belum ada data penjualan"
        text="Masukkan riwayat penjualan agar SajiTepat bisa memberi rekomendasi produksi.">
        <RouterLink class="btn btn-primary" to="/impor">Impor CSV</RouterLink>
        <RouterLink class="btn btn-ghost" to="/riwayat?isi=1">Isi manual</RouterLink>
      </EmptyState>

      <template v-else>
        <!-- Angka utama -->
        <div class="kpis">
          <RouterLink to="/rencana" class="kpi hero">
            <span class="k-label">Rencana hari ini</span>
            <b class="k-num num">{{ num(planTotal) }}<small> porsi</small></b>
            <span class="k-foot">{{ decided }}/{{ items.length }} menu dikonfirmasi <ChevronRight :size="14" /></span>
          </RouterLink>
          <div class="kpi">
            <span class="k-label">Terjual</span>
            <b class="k-num num">{{ num(t.sold) }}</b>
            <span class="k-foot" :class="soldDelta === null ? '' : soldDelta >= 0 ? 'good' : 'bad'">
              {{ soldDelta === null ? `${range} hari terakhir` : `${soldDelta >= 0 ? '+' : ''}${num(soldDelta, 1)}% vs sebelumnya` }}
            </span>
          </div>
          <div class="kpi">
            <span class="k-label">Terbuang</span>
            <b class="k-num num">{{ pct(t.waste_rate) }}</b>
            <span class="k-foot" :class="wasteDelta === null ? '' : wasteDelta <= 0 ? 'good' : 'bad'">
              {{ num(t.wasted) }} porsi<template v-if="wasteDelta !== null"> · {{ wasteDelta <= 0 ? 'turun' : 'naik' }} {{ num(Math.abs(wasteDelta), 1) }} poin</template>
            </span>
          </div>
          <div class="kpi">
            <span class="k-label">Stok habis</span>
            <b class="k-num num">{{ t.stockout_days }}<small>×</small></b>
            <span class="k-foot">menu × hari</span>
          </div>
        </div>

        <!-- Grafik + perhatian -->
        <div class="main">
          <section class="card chart-card">
            <div class="card-head">
              <h2>Produksi harian</h2>
              <div class="legend">
                <span><i style="background: var(--c-sold)" />Terjual</span>
                <span><i style="background: var(--c-unsold)" />Sisa</span>
                <span><i style="background: var(--c-wasted)" />Terbuang</span>
              </div>
            </div>
            <TrendChart :series="summary.series" />
          </section>

          <section class="card side">
            <h2>Perlu perhatian</h2>
            <RouterLink v-for="a in attention" :key="a.title" :to="a.to" class="attn">
              <span class="icon-box" :class="'t-' + a.tone"><component :is="a.icon" :size="17" /></span>
              <span>{{ a.title }}</span>
              <ChevronRight :size="16" class="go" />
            </RouterLink>
            <div v-if="!attention.length" class="calm"><span class="icon-box t-ok"><Check :size="17" /></span> Semua aman hari ini</div>
            <div class="side-foot">
              <span>Perkiraan omzet</span>
              <b class="num">{{ idr(t.revenue_idr) }}</b>
            </div>
          </section>
        </div>

        <!-- Rencana hari ini -->
        <section class="card pad-0">
          <div class="card-head pad">
            <h2>Rencana hari ini</h2>
            <RouterLink to="/rencana" class="link">Buka rencana <ChevronRight :size="16" /></RouterLink>
          </div>
          <table class="table plan">
            <thead><tr><th>Menu</th><th class="r">Rekomendasi</th><th class="r">Rencana</th><th class="r">Status</th></tr></thead>
            <tbody>
              <tr v-for="it in items" :key="it.id">
                <td><b>{{ it.menu_name }}</b></td>
                <td class="r num muted">{{ it.recommended ?? '—' }}</td>
                <td class="r num"><b>{{ it.final_quantity ?? '—' }}</b></td>
                <td class="r">
                  <span v-if="it.final_quantity !== null" class="st ok">Dikonfirmasi</span>
                  <span v-else-if="it.method === 'cold_start'" class="st orange">Isi manual</span>
                  <span v-else class="st wait">Menunggu</span>
                </td>
              </tr>
            </tbody>
          </table>
        </section>

        <!-- Rincian per menu (dilipat) -->
        <button class="more" type="button" @click="showMenus = !showMenus">
          <ChevronDown :size="16" :class="{ rot: showMenus }" /> {{ showMenus ? 'Sembunyikan' : 'Lihat' }} rincian per menu
        </button>
        <section v-if="showMenus" class="card pad-0">
          <div class="table-wrap">
            <table class="table">
              <thead>
                <tr><th>Menu</th><th class="r">Terjual</th><th class="r">Diproduksi</th><th class="r">Terbuang</th><th class="r">% terbuang</th><th class="r">Stok habis</th><th class="r">Biaya terbuang</th></tr>
              </thead>
              <tbody>
                <tr v-for="m in summary.per_menu" :key="m.menu_id">
                  <td><b>{{ m.menu_name }}</b></td>
                  <td class="r num">{{ num(m.sold) }}</td>
                  <td class="r num">{{ m.produced_known ? num(m.produced) : '—' }}</td>
                  <td class="r num">{{ m.wasted_known ? num(m.wasted) : '—' }}</td>
                  <td class="r num">{{ pct(m.waste_rate) }}</td>
                  <td class="r num">{{ m.stockout_days }}</td>
                  <td class="r num">{{ idr(m.waste_cost_idr) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>
      </template>
    </template>
  </div>
</template>

<style scoped>
.seg { display: inline-flex; background: var(--line); border-radius: 12px; padding: 4px; gap: 2px; }
.seg button { border: 0; background: transparent; font: inherit; font-size: 0.82rem; font-weight: 700; color: var(--muted); padding: 7px 12px; border-radius: 9px; cursor: pointer; }
.seg button.on { background: var(--surface); color: var(--ink); box-shadow: var(--shadow-sm); }

.kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px; margin-bottom: 20px; }
.kpi { display: flex; flex-direction: column; gap: 6px; padding: 20px 22px; border-radius: var(--radius); background: var(--surface); border: 1px solid var(--line); text-decoration: none !important; color: inherit; }
.kpi.hero { background: linear-gradient(145deg, var(--brand-700), var(--brand)); border: 0; color: #fff; }
.k-label { font-size: 0.82rem; font-weight: 600; color: var(--muted); }
.hero .k-label { color: rgba(255, 255, 255, 0.8); }
.k-num { font-size: 2.1rem; font-weight: 800; letter-spacing: -0.045em; line-height: 1.1; }
.k-num small { font-size: 0.95rem; font-weight: 600; letter-spacing: 0; color: var(--muted); }
.hero .k-num small { color: rgba(255, 255, 255, 0.8); }
.k-foot { display: inline-flex; align-items: center; gap: 4px; font-size: 0.8rem; font-weight: 650; color: var(--muted); }
.hero .k-foot { color: rgba(255, 255, 255, 0.9); }
.k-foot.good { color: var(--brand); }
.k-foot.bad { color: var(--danger); }

.main { display: grid; grid-template-columns: minmax(0, 1fr) 320px; gap: 16px; margin-bottom: 20px; }
.chart-card .card-head { flex-wrap: wrap; }
.legend { display: flex; gap: 14px; font-size: 0.78rem; color: var(--muted); }
.legend span { display: inline-flex; align-items: center; gap: 6px; }
.legend i { width: 8px; height: 8px; border-radius: 50%; display: inline-block; }
.side { display: flex; flex-direction: column; gap: 10px; }
.side h2 { margin-bottom: 4px; }
.attn { display: flex; align-items: center; gap: 12px; padding: 12px; border-radius: 14px; background: var(--surface-2); text-decoration: none !important; color: var(--ink); font-size: 0.88rem; font-weight: 600; transition: background 0.15s; }
.attn:hover { background: var(--line-2); }
.attn .go { margin-left: auto; color: var(--muted); flex: none; }
.calm { display: flex; align-items: center; gap: 12px; padding: 12px; font-size: 0.88rem; font-weight: 600; color: var(--brand-700); }
.t-warn { background: var(--warn-50); color: var(--warn); }
.t-danger { background: var(--danger-50); color: var(--danger); }
.t-stockout { background: var(--stockout-50); color: var(--c-stockout); }
.t-ok { background: var(--brand-50); color: var(--brand); }
.side-foot { margin-top: auto; padding-top: 14px; border-top: 1px solid var(--line-2); display: flex; flex-direction: column; gap: 2px; }
.side-foot span { font-size: 0.78rem; color: var(--muted); }
.side-foot b { font-size: 1.25rem; font-weight: 800; letter-spacing: -0.02em; }

.pad { padding: 18px 22px 10px; }
.link { display: inline-flex; align-items: center; gap: 2px; font-weight: 700; font-size: 0.88rem; }
.plan td { padding-top: 13px; padding-bottom: 13px; }
.plan th:first-child, .plan td:first-child { padding-left: 22px; }
.plan th:last-child, .plan td:last-child { padding-right: 22px; }
.st { display: inline-flex; align-items: center; gap: 6px; font-size: 0.8rem; font-weight: 650; }
.st::before { content: ''; width: 7px; height: 7px; border-radius: 50%; background: currentColor; }
.st.ok { color: var(--brand); }
.st.wait { color: var(--warn); }
.st.orange { color: var(--accent-700); }
.more { display: inline-flex; align-items: center; gap: 6px; margin: 16px 0 12px; border: 0; background: none; font: inherit; font-size: 0.88rem; font-weight: 700; color: var(--muted); cursor: pointer; padding: 0; }
.more:hover { color: var(--ink); }
.more svg { transition: transform 0.15s; }
.more svg.rot { transform: rotate(180deg); }
.foot-note { display: flex; gap: 6px; align-items: center; padding: 12px 22px; font-size: 0.8rem; color: var(--muted); border-top: 1px solid var(--line-2); }
@media (max-width: 1100px) {
  .kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .main { grid-template-columns: 1fr; }
}
</style>
