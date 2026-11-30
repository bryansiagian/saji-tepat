<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { ChevronLeft, ChevronRight, CalendarDays, UtensilsCrossed, Trophy, Search, X, SlidersHorizontal, Tag } from 'lucide-vue-next'
import RecommendationCard from '../components/RecommendationCard.vue'
import EmptyState from '../components/EmptyState.vue'
import Modal from '../components/Modal.vue'
import HelpTip from '../components/HelpTip.vue'
import { api, errMsg } from '../api/client'
import type { Backtest, Recommendation, RecommendationList } from '../api/types'
import { useAuth } from '../stores/auth'
import { addDays, dayLong, num, pct, parseDay } from '../lib/format'

const auth = useAuth()
const date = ref(auth.today)
const data = ref<RecommendationList | null>(null)
const loading = ref(true)
const error = ref('')
const bt = ref<Backtest | null>(null)
const btLoading = ref(false)
const btDays = ref(28)
const btMenu = ref('')
const cat = ref('')
const q = ref('')
const statusFilter = ref<'all' | 'pending' | 'decided' | 'overridden'>('all')
const shown = computed(() => {
  const items = data.value?.items ?? []
  const term = q.value.trim().toLowerCase()
  return items.filter((i) => {
    if (cat.value && (cat.value === 'none' ? i.category_id !== null : i.category_id !== cat.value)) return false
    if (term && !i.menu_name.toLowerCase().includes(term)) return false
    if (statusFilter.value === 'pending' && i.final_quantity !== null) return false
    if (statusFilter.value === 'decided' && i.final_quantity === null) return false
    if (statusFilter.value === 'overridden' && !i.overridden) return false
    return true
  })
})
const hasUncategorized = computed(() => (data.value?.items ?? []).some((i) => i.category_id === null))
// Kategori yang dipilih terhapus → kembali ke "Semua".
watch(() => auth.categories, (cs) => { if (cat.value && cat.value !== 'none' && !cs.some((c) => c.id === cat.value)) cat.value = '' })

async function load() {
  loading.value = true
  error.value = ''
  try {
    data.value = await api.get<RecommendationList>(`/api/v1/recommendations?date=${date.value}`)
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    loading.value = false
  }
}
onMounted(() => {
  void auth.loadMenus()
  void load()
})
watch(date, load)

function onUpdated(r: Recommendation) {
  if (!data.value) return
  const i = data.value.items.findIndex((x) => x.id === r.id)
  if (i >= 0) data.value.items[i] = r
}

const total = computed(() => data.value?.items.reduce((s, i) => s + (i.final_quantity ?? i.recommended ?? 0), 0) ?? 0)
const decidedCount = computed(() => data.value?.items.filter((i) => i.final_quantity !== null).length ?? 0)
const relative = computed(() => {
  const diff = (new Date(date.value).getTime() - new Date(auth.today).getTime()) / 86400000
  return diff === 0 ? 'Hari ini' : diff === 1 ? 'Besok' : diff === -1 ? 'Kemarin' : ''
})

const HARI = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab']
const strip = computed(() =>
  Array.from({ length: 7 }, (_, i) => addDays(date.value, i - 3)).map((d) => ({
    d, wd: HARI[parseDay(d).getDay()], n: parseDay(d).getDate(), today: d === auth.today, future: d > addDays(auth.today, 14),
  })),
)
const progress = computed(() => (data.value?.items.length ? Math.round((decidedCount.value / data.value.items.length) * 100) : 0))

async function openBacktest(menuId: string) {
  btMenu.value = menuId
  btLoading.value = true
  bt.value = null
  try {
    bt.value = await api.get<Backtest>(`/api/v1/recommendations/backtest?menu_id=${menuId}&days=${btDays.value}`)
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    btLoading.value = false
  }
}
watch(btDays, () => btMenu.value && openBacktest(btMenu.value))
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div class="title-help">
        <h1>Rencana Produksi</h1>
        <HelpTip
          title="Cara Kerja Rencana Produksi"
          :items="[
            { label: 'Estimasi statistik', text: 'Rekomendasi dihitung dari pola penjualan hari yang sama ditambah koreksi tren terbaru (bukan jaminan pasti).' },
            { label: 'Hari stok habis', text: 'Dianggap batas bawah permintaan karena penjualan bisa lebih tinggi bila stok tidak habis.' },
            { label: 'Hari libur & tanpa rekap', text: 'Dianggap toko tutup dan tidak ikut menurunkan rata-rata.' },
            { label: 'Ubah jumlah', text: 'Kamu bebas menyetujui atau mengubah angka rencana dengan alasan; data riwayat tidak ikut berubah.' },
          ]"
        />
      </div>
    </div>

    <div class="plan-top">
      <div class="strip card">
        <button class="btn btn-ghost btn-icon" aria-label="Minggu sebelumnya" @click="date = addDays(date, -7)"><ChevronLeft :size="18" /></button>
        <div class="days">
          <button v-for="x in strip" :key="x.d" type="button" class="day" :class="{ on: x.d === date, today: x.today }" :disabled="x.future" @click="date = x.d">
            <small>{{ x.wd }}</small><b class="num">{{ x.n }}</b><i />
          </button>
        </div>
        <button class="btn btn-ghost btn-icon" aria-label="Minggu berikutnya" :disabled="addDays(date, 7) > addDays(auth.today, 14)" @click="date = addDays(date, 7)"><ChevronRight :size="18" /></button>
        <input v-model="date" type="date" class="input sm date-in" :max="addDays(auth.today, 14)" aria-label="Pilih tanggal" />
      </div>
      <div class="sum card">
        <div class="sum-h"><CalendarDays :size="16" /> {{ dayLong(date) }} <span v-if="relative" class="badge green">{{ relative }}</span></div>
        <div class="sum-row">
          <div><small>Total rencana</small><b class="num">{{ num(total) }} <em>porsi</em></b></div>
          <div><small>Dikonfirmasi</small><b class="num">{{ decidedCount }}/{{ data?.items.length ?? 0 }}</b></div>
          <div><small>Buffer</small><b class="num">{{ data?.buffer_percent ?? auth.store?.buffer_percent }}%</b></div>
        </div>
        <div class="pg"><div :style="{ width: progress + '%' }" /></div>
      </div>
    </div>

    <div v-if="error" class="alert danger">{{ error }}</div>

    <div v-if="loading && !data" class="grid grid-2"><div v-for="i in 4" :key="i" class="skeleton" style="height: 260px" /></div>
    <EmptyState v-else-if="data && !data.items.length" class="card" :icon="UtensilsCrossed" title="Belum ada menu aktif" text="Tambahkan menu terlebih dahulu untuk membuat rencana produksi.">
      <RouterLink to="/menu" class="btn btn-primary">Kelola menu</RouterLink>
    </EmptyState>
    <template v-else-if="data">
    <div class="toolbar">
      <div class="search card">
        <Search :size="18" />
        <input v-model="q" class="search-in" placeholder="Cari menu…" aria-label="Cari menu" />
        <button v-if="q" class="clear" aria-label="Hapus pencarian" @click="q = ''"><X :size="16" /></button>
      </div>
      <div class="filter-box card">
        <Tag :size="16" />
        <select v-model="cat" class="filter-sel" aria-label="Filter kategori">
          <option value="">Semua kategori</option>
          <option v-for="c in auth.categories" :key="c.id" :value="c.id">{{ c.name }}</option>
          <option v-if="hasUncategorized && auth.categories.length" value="none">Tanpa kategori</option>
        </select>
      </div>
      <div class="filter-box card">
        <SlidersHorizontal :size="16" />
        <select v-model="statusFilter" class="filter-sel" aria-label="Filter status">
          <option value="all">Semua status</option>
          <option value="pending">Menunggu</option>
          <option value="decided">Dikonfirmasi</option>
          <option value="overridden">Diubah</option>
        </select>
      </div>
    </div>
    <p v-if="!shown.length" class="muted">Tidak ada menu yang cocok.</p>
    <div class="grid grid-2">
      <RecommendationCard v-for="it in shown" :key="it.id + it.target_date" :item="it" @updated="onUpdated" @backtest="openBacktest" />
    </div>
    </template>

    <Modal v-if="btMenu" :title="`Uji akurasi mundur${bt ? ' · ' + bt.menu_name : ''}`" wide @close="btMenu = ''">
      <div class="row" style="margin-bottom: 14px">
        <span class="label">Periode uji</span>
        <select v-model.number="btDays" class="input sm" style="width: auto">
          <option :value="14">14 hari</option><option :value="28">28 hari</option><option :value="56">56 hari</option>
        </select>
      </div>
      <div v-if="btLoading" class="skeleton" style="height: 180px" />
      <template v-else-if="bt">
        <table class="table">
          <thead><tr><th>Metode</th><th class="r">Hari diuji</th><th class="r">MAE (porsi)</th><th class="r">WAPE</th><th class="r">Bias</th></tr></thead>
          <tbody>
            <tr v-for="s in bt.result.scores" :key="s.name" :class="{ hl: s.name === 'engine' }">
              <td><Trophy v-if="s.better_than_baselines" :size="14" style="color: var(--accent); vertical-align: -2px" /> {{ s.label }}</td>
              <td class="r num">{{ s.n }}</td>
              <td class="r num"><b>{{ num(s.mae, 2) }}</b></td>
              <td class="r num">{{ pct(s.wape) }}</td>
              <td class="r num">{{ s.bias === null ? '—' : (s.bias > 0 ? '+' : '') + num(s.bias, 2) }}</td>
            </tr>
          </tbody>
        </table>
      </template>
    </Modal>
  </div>
</template>

<style scoped>
.plan-top { display: grid; grid-template-columns: 1fr 380px; gap: 14px; margin-bottom: 14px; }
.strip { display: flex; align-items: center; gap: 10px; padding: 12px 14px; flex-wrap: wrap; }
.days { display: flex; gap: 8px; flex: 1; justify-content: space-between; min-width: 0; overflow-x: auto; }
.day { flex: 1; min-width: 52px; max-width: 72px; display: flex; flex-direction: column; align-items: center; gap: 2px; padding: 8px 0; border-radius: 14px; border: 1px solid var(--line); background: var(--surface); font: inherit; cursor: pointer; transition: border-color 0.15s; }
.day:hover:not(:disabled) { border-color: var(--line-strong); }
.day:disabled { opacity: 0.4; cursor: not-allowed; }
.day small { font-size: 0.72rem; color: var(--muted); font-weight: 600; }
.day b { font-size: 1.1rem; font-weight: 800; }
.day i { width: 6px; height: 6px; border-radius: 50%; background: transparent; }
.day.today i { background: var(--accent); }
.day.on { background: var(--brand); border-color: var(--brand); color: #fff; }
.day.on small { color: rgba(255, 255, 255, 0.85); }
.date-in { width: 150px; }
.sum { padding: 14px 18px; display: flex; flex-direction: column; gap: 10px; }
.sum-h { display: flex; align-items: center; gap: 8px; font-weight: 700; font-size: 0.9rem; color: var(--ink); }
.sum-h svg { color: var(--brand); }
.sum-row { display: flex; justify-content: space-between; gap: 12px; }
.sum-row div { display: flex; flex-direction: column; }
.sum-row small { color: var(--muted); font-size: 0.75rem; }
.sum-row b { font-size: 1.25rem; font-weight: 800; letter-spacing: -0.02em; }
.sum-row em { font-style: normal; font-size: 0.8rem; color: var(--muted); font-weight: 600; }
.pg { height: 6px; border-radius: 99px; background: var(--brand-100); overflow: hidden; }
.pg div { height: 100%; background: var(--brand); border-radius: 99px; transition: width 0.3s; }
.note { margin-bottom: 16px; }
.toolbar { display: flex; gap: 12px; margin-bottom: 14px; align-items: stretch; }
.search { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; padding: 0 16px; height: 48px; color: var(--muted); }
.search:focus-within { border-color: var(--brand); box-shadow: var(--focus); }
.search-in { flex: 1; border: 0; outline: none; background: transparent; font: inherit; font-size: 0.94rem; color: var(--ink); min-width: 0; }
.clear { border: 0; background: var(--surface-2); border-radius: 50%; width: 28px; height: 28px; display: grid; place-items: center; cursor: pointer; color: var(--muted); flex: none; }
.filter-box { display: flex; align-items: center; gap: 8px; padding: 0 14px; height: 48px; color: var(--muted); min-width: 0; }
.filter-box:focus-within { border-color: var(--brand); box-shadow: var(--focus); }
.filter-sel { flex: 1; min-width: 0; border: 0; outline: none; background: transparent; font: inherit; font-size: 0.9rem; font-weight: 600; color: var(--ink); cursor: pointer; }
.hl { background: var(--brand-50); }
.bt-note { margin-top: 12px; }
@media (max-width: 1100px) { .plan-top { grid-template-columns: minmax(0, 1fr); } }
@media (max-width: 640px) {
  .date-in { width: 100%; }
  .toolbar { display: grid; grid-template-columns: minmax(0, 1fr); gap: 10px; }
  .search, .filter-box { flex: none; width: 100%; height: 48px; }
}
</style>
