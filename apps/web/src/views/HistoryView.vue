<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Table2, Pencil, Trash2, Save, Smartphone, History as HistoryIcon, Search, Upload, ShoppingBag, Trash, PackageX, CalendarCheck } from 'lucide-vue-next'
import NumField from '../components/NumField.vue'
import TriState from '../components/TriState.vue'
import Modal from '../components/Modal.vue'
import EmptyState from '../components/EmptyState.vue'
import { api, ApiError, errMsg } from '../api/client'
import type { DailyRecord, LedgerScan, RecordInput } from '../api/types'
import { useAuth } from '../stores/auth'
import { addDays, dayShort, num, pct, weekdayName, SOURCE_LABEL, dateTime } from '../lib/format'
import { isBlank, validateRecord } from '../lib/validate'
import { toast } from '../lib/toast'

const auth = useAuth()
const route = useRoute()
const router = useRouter()
const from = ref(addDays(auth.today, -29))
const to = ref(auth.today)
const menuFilter = ref('')
const records = ref<DailyRecord[]>([])
const loading = ref(true)
const q = ref('')

async function load() {
  loading.value = true
  try {
    const mf = menuFilter.value ? `&menu_id=${menuFilter.value}` : ''
    const r = await api.get<{ records: DailyRecord[] }>(`/api/v1/daily-records?from=${from.value}&to=${to.value}${mf}`)
    records.value = r.records
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    loading.value = false
  }
}
onMounted(async () => {
  if (!auth.menus.length) await auth.loadMenus()
  load()
  if (route.query.isi) openGrid()
  if (route.query.scan) loadScans()
})
watch([from, to, menuFilter], load)

const shown = computed(() => {
  const s = q.value.trim().toLowerCase()
  return s ? records.value.filter((r) => r.menu_name.toLowerCase().includes(s) || (r.note || '').toLowerCase().includes(s)) : records.value
})

/** Rekap dikelompokkan per tanggal (terbaru di atas) dengan total harian. */
const groups = computed(() => {
  const m = new Map<string, DailyRecord[]>()
  for (const r of shown.value) {
    if (!m.has(r.business_date)) m.set(r.business_date, [])
    m.get(r.business_date)!.push(r)
  }
  return [...m.entries()]
    .sort((a, b) => b[0].localeCompare(a[0]))
    .map(([date, items]) => {
      const open = items.filter((r) => !r.is_closed)
      const sum = (k: 'produced' | 'sold' | 'wasted') => {
        const v = open.filter((r) => r[k] !== null)
        return v.length ? v.reduce((a, r) => a + (r[k] ?? 0), 0) : null
      }
      return { date, items, closed: open.length === 0, produced: sum('produced'), sold: sum('sold'), wasted: sum('wasted'), stockout: open.filter((r) => r.stockout).length }
    })
})
/**
 * Linimasa: setiap tanggal dari rekap paling awal yang dimuat sampai akhir rentang.
 * Tanggal tanpa rekap dianggap LIBUR; begitu rekapnya diisi (kapan pun), tanggal itu otomatis jadi hari kerja.
 */
const timeline = computed(() => {
  if (!groups.value.length || q.value.trim()) return groups.value.map((g) => ({ ...g, noInput: false }))
  const byDate = new Map(groups.value.map((g) => [g.date, g]))
  const earliest = groups.value[groups.value.length - 1].date
  const end = to.value < auth.today ? to.value : auth.today
  const out: ((typeof groups.value)[number] & { noInput: boolean })[] = []
  for (let d = end; d >= earliest; d = addDays(d, -1)) {
    const g = byDate.get(d)
    out.push(g ? { ...g, noInput: false } : { date: d, items: [], closed: true, produced: null, sold: null, wasted: null, stockout: 0, noInput: true })
  }
  return out
})
const totals = computed(() => {
  const open = shown.value.filter((r) => !r.is_closed)
  const withProd = open.filter((r) => r.produced !== null && r.wasted !== null)
  const prod = withProd.reduce((a, r) => a + (r.produced ?? 0), 0)
  return {
    days: groups.value.filter((g) => !g.closed).length,
    sold: open.reduce((a, r) => a + (r.sold ?? 0), 0),
    wasted: open.reduce((a, r) => a + (r.wasted ?? 0), 0),
    wasteRate: prod ? (withProd.reduce((a, r) => a + (r.wasted ?? 0), 0) / prod) * 100 : null,
    stockout: open.filter((r) => r.stockout).length,
  }
})
const rangeDays = computed(() => Math.round((new Date(to.value).getTime() - new Date(from.value).getTime()) / 86400000) + 1)
function setRange(n: number) {
  to.value = auth.today
  from.value = addDays(auth.today, -(n - 1))
}
const initials = (name: string) => name.split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
const menuIdx = computed(() => new Map(auth.menus.map((m, i) => [m.id, i])))

// ---------- Edit satu rekap ----------
const edit = ref<(RecordInput & { id: string; menu_name: string }) | null>(null)
const editErr = ref<Record<string, string>>({})
function openEdit(r: DailyRecord) {
  editErr.value = {}
  edit.value = { id: r.id, menu_id: r.menu_id, menu_name: r.menu_name, business_date: r.business_date, produced: r.produced, sold: r.sold,
    wasted: r.wasted, stockout: r.stockout, is_closed: r.is_closed, note: r.note }
}
async function saveEdit() {
  if (!edit.value) return
  const { id: _id, menu_name: _n, ...payload } = edit.value
  editErr.value = validateRecord(payload, auth.today)
  if (Object.keys(editErr.value).length) return
  try {
    await api.put('/api/v1/daily-records', { records: [payload] })
    toast('Rekap diperbarui.')
    edit.value = null
    load()
  } catch (e) {
    if (e instanceof ApiError) editErr.value = Object.fromEntries(Object.entries(e.fields).map(([k, v]) => [k.replace(/^records\[0\]\./, ''), v]))
    toast(errMsg(e), 'error')
  }
}

const toDelete = ref<DailyRecord | null>(null)
async function confirmDelete() {
  if (!toDelete.value) return
  try {
    await api.del(`/api/v1/daily-records/${toDelete.value.id}`)
    toast('Rekap dihapus.')
    toDelete.value = null
    load()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}

// ---------- Grid isi manual ----------
const grid = ref(false)
const gMenu = ref('')
const gDays = ref(14)
const gEnd = ref(auth.today)
const gRows = ref<RecordInput[]>([])
const gErr = ref<Record<string, Record<string, string>>>({})
const gSaving = ref(false)

function openGrid() {
  grid.value = true
  gMenu.value = gMenu.value || auth.activeMenus[0]?.id || ''
  buildGrid()
}
async function buildGrid() {
  if (!gMenu.value) return
  gErr.value = {}
  const start = addDays(gEnd.value, -(gDays.value - 1))
  const r = await api.get<{ records: DailyRecord[] }>(`/api/v1/daily-records?from=${start}&to=${gEnd.value}&menu_id=${gMenu.value}`)
  const by = new Map(r.records.map((x) => [x.business_date, x]))
  const rows: RecordInput[] = []
  for (let d = gEnd.value; d >= start; d = addDays(d, -1)) {
    const x = by.get(d)
    rows.push({ menu_id: gMenu.value, business_date: d, produced: x?.produced ?? null, sold: x?.sold ?? null, wasted: x?.wasted ?? null,
      stockout: x?.stockout ?? null, is_closed: x?.is_closed ?? false, note: x?.note ?? null })
  }
  gRows.value = rows
}
watch([gMenu, gDays, gEnd], () => grid.value && buildGrid())

async function saveGrid() {
  const filled = gRows.value.filter((r) => !isBlank(r))
  const errs: Record<string, Record<string, string>> = {}
  for (const r of filled) {
    const e = validateRecord(r, auth.today)
    if (Object.keys(e).length) errs[r.business_date] = e
  }
  gErr.value = errs
  if (Object.keys(errs).length) return toast('Ada baris yang belum valid.', 'error')
  if (!filled.length) return toast('Belum ada angka yang diisi.', 'info')
  gSaving.value = true
  try {
    const res = await api.put<{ created: number; updated: number }>('/api/v1/daily-records', { records: filled })
    toast(`${res.created} rekap baru, ${res.updated} diperbarui.`)
    grid.value = false
    router.replace({ query: {} })
    load()
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    gSaving.value = false
  }
}

// ---------- Scan buku (dari aplikasi Android) ----------
const scans = ref<LedgerScan[] | null>(null)
async function loadScans() {
  try {
    scans.value = (await api.get<{ scans: LedgerScan[] }>('/api/v1/ledger-scans')).scans
  } catch {
    scans.value = []
  }
}
const SCAN_STATUS: Record<string, [string, string]> = {
  processing: ['Diproses AI', 'blue'], needs_review: ['Menunggu tinjauan', 'amber'], failed: ['Gagal', 'red'],
  confirmed: ['Tersimpan', 'green'], discarded: ['Dibuang', ''],
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div>
        <h1>Riwayat Penjualan</h1>
        <p>Semua rekap per menu per hari, dikelompokkan per tanggal. Angka kosong (—) berarti tidak diketahui.</p>
      </div>
      <div class="row">
        <button class="btn btn-ghost" @click="loadScans"><Smartphone :size="17" /> Scan buku</button>
        <RouterLink to="/impor" class="btn btn-ghost"><Upload :size="17" /> Impor CSV</RouterLink>
        <button class="btn btn-primary" @click="openGrid"><Table2 :size="17" /> Isi manual</button>
      </div>
    </div>

    <section v-if="scans" class="card scan-card">
      <div class="card-head">
        <div>
          <h2><Smartphone :size="18" style="vertical-align: -3px" /> Smart Ledger Scan</h2>
          <p>Foto halaman buku catatan dengan aplikasi Android SajiTepat. AI membaca isinya, Anda meninjau & mengonfirmasi sebelum data tersimpan.</p>
        </div>
        <button class="btn btn-ghost btn-sm" @click="scans = null">Tutup</button>
      </div>
      <p v-if="!scans.length" class="muted small">Belum ada scan. Buka aplikasi Android → Riwayat → Scan buku.</p>
      <div v-else class="table-wrap">
        <table class="table">
          <thead><tr><th>Waktu</th><th>Status</th><th class="r">Baris terbaca</th><th class="r">Durasi</th></tr></thead>
          <tbody>
            <tr v-for="s in scans" :key="s.id">
              <td>{{ dateTime(s.created_at) }}</td>
              <td><span class="badge" :class="SCAN_STATUS[s.status]?.[1]">{{ SCAN_STATUS[s.status]?.[0] }}</span>
                <span v-if="s.error_message" class="muted small"> {{ s.error_message }}</span></td>
              <td class="r num">{{ s.rows.length }}</td>
              <td class="r num">{{ s.duration_ms ? Math.round(s.duration_ms / 1000) + ' dtk' : '—' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>

    <div class="kpis">
      <div class="kpi card"><span class="icon-box" style="background: var(--brand-50); color: var(--brand)"><CalendarCheck :size="18" /></span><div><small>Hari tercatat</small><b class="num">{{ totals.days }}<em> / {{ rangeDays }} hari</em></b></div></div>
      <div class="kpi card"><span class="icon-box" style="background: var(--brand-50); color: var(--c-sold)"><ShoppingBag :size="18" /></span><div><small>Terjual</small><b class="num">{{ num(totals.sold) }}<em> porsi</em></b></div></div>
      <div class="kpi card"><span class="icon-box" style="background: var(--danger-50); color: var(--c-wasted)"><Trash :size="18" /></span><div><small>Terbuang</small><b class="num">{{ num(totals.wasted) }}<em> · {{ pct(totals.wasteRate) }}</em></b></div></div>
      <div class="kpi card"><span class="icon-box" style="background: var(--stockout-50); color: var(--c-stockout)"><PackageX :size="18" /></span><div><small>Stok habis</small><b class="num">{{ totals.stockout }}<em>× menu</em></b></div></div>
    </div>

    <div class="filters card">
      <div class="field"><label>Rentang cepat</label>
        <div class="seg">
          <button v-for="n in [7, 14, 30, 60]" :key="n" type="button" :class="{ on: rangeDays === n && to === auth.today }" @click="setRange(n)">{{ n }} hari</button>
        </div>
      </div>
      <div class="field"><label>Dari</label><input v-model="from" type="date" class="input sm" :max="to" /></div>
      <div class="field"><label>Sampai</label><input v-model="to" type="date" class="input sm" :max="auth.today" /></div>
      <div class="field"><label>Menu</label>
        <select v-model="menuFilter" class="input sm">
          <option value="">Semua menu</option>
          <option v-for="m in auth.menus" :key="m.id" :value="m.id">{{ m.name }}</option>
        </select>
      </div>
      <div class="field grow"><label>Cari</label>
        <div class="search"><Search :size="15" /><input v-model="q" class="input sm" placeholder="Menu atau catatan" /></div>
      </div>
    </div>

    <section class="card pad-0">
      <div v-if="loading" class="skeleton" style="height: 300px; margin: 16px" />
      <EmptyState v-else-if="!shown.length" :icon="HistoryIcon" title="Tidak ada rekap pada periode ini" text="Ubah filter, atau tambahkan data lewat isi manual / impor CSV." />
      <div v-else class="table-wrap">
        <table class="table hist">
          <colgroup>
            <col style="width: 104px" /><col /><col style="width: 96px" /><col style="width: 80px" /><col style="width: 88px" />
            <col style="width: 64px" /><col style="width: 92px" /><col style="width: 80px" /><col style="width: 140px" /><col style="width: 92px" />
          </colgroup>
          <thead>
            <tr><th>Tanggal</th><th>Menu</th><th class="r">Diproduksi</th><th class="r">Terjual</th><th class="r">Terbuang</th>
              <th class="r">Sisa</th><th class="c">Stok habis</th><th class="c">Sumber</th><th>Catatan</th><th class="r">Aksi</th></tr>
          </thead>
          <tbody v-for="g in timeline" :key="g.date" class="grp">
            <tr v-if="g.noInput" class="first closed libur">
              <td class="date-cell"><b>{{ weekdayName(g.date) }}</b><span>{{ dayShort(g.date) }}</span></td>
              <td colspan="8" class="closed-cell">{{ g.date === auth.today ? 'Belum ada rekap hari ini' : 'Tidak ada rekap' }} · dianggap libur</td>
              <td class="r nowrap"><RouterLink class="btn btn-ghost btn-sm" :to="{ name: 'recap', query: { date: g.date } }">Isi rekap</RouterLink></td>
            </tr>
            <tr v-for="(r, idx) in g.items" :key="r.id" :class="{ first: idx === 0, closed: r.is_closed }">
              <td class="date-cell">
                <template v-if="idx === 0">
                  <b>{{ weekdayName(g.date) }}</b>
                  <span>{{ dayShort(g.date) }}</span>
                </template>
              </td>
              <td>
                <div class="menu-cell">
                  <span class="av" :class="(menuIdx.get(r.menu_id) ?? 0) % 2 ? 'g' : 'o'">{{ initials(r.menu_name) }}</span>
                  <span class="mn">{{ r.menu_name }}</span>
                </div>
              </td>
              <template v-if="r.is_closed">
                <td colspan="5" class="closed-cell">Tidak dijual</td>
              </template>
              <template v-else>
                <td class="r num" :class="{ null: r.produced === null }">{{ num(r.produced) }}</td>
                <td class="r num strong" :class="{ null: r.sold === null }">{{ num(r.sold) }}</td>
                <td class="r num" :class="{ null: r.wasted === null, waste: !!r.wasted }">{{ num(r.wasted) }}</td>
                <td class="r num" :class="{ null: r.unsold === null }">{{ num(r.unsold) }}</td>
                <td class="c"><span v-if="r.stockout" class="badge purple">Habis</span><span v-else-if="r.stockout === false" class="muted">–</span><span v-else class="null">?</span></td>
              </template>
              <td class="c"><span class="src" :class="{ orange: r.source === 'vision_confirmed', blue: r.source === 'csv' }">{{ SOURCE_LABEL[r.source] }}</span></td>
              <td class="note-cell" :title="r.note || ''">{{ r.note || '' }}</td>
              <td class="r nowrap">
                <button class="btn btn-ghost btn-icon btn-sm" aria-label="Ubah" @click="openEdit(r)"><Pencil :size="15" /></button>
                <button class="btn btn-ghost btn-icon btn-sm" aria-label="Hapus" @click="toDelete = r"><Trash2 :size="15" /></button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>

    <!-- Edit -->
    <Modal v-if="edit" :title="`Ubah rekap · ${edit.menu_name}`" :subtitle="dayShort(edit.business_date)" @close="edit = null">
      <div class="stack">
        <label class="check"><input v-model="edit.is_closed" type="checkbox" /> Tidak dijual hari itu</label>
        <div class="grid grid-3">
          <div class="field"><label>Diproduksi</label><NumField v-model="edit.produced" :disabled="edit.is_closed" :invalid="!!editErr.produced" /></div>
          <div class="field"><label>Terjual</label><NumField v-model="edit.sold" :disabled="edit.is_closed" :invalid="!!editErr.sold" /></div>
          <div class="field"><label>Terbuang</label><NumField v-model="edit.wasted" :disabled="edit.is_closed" :invalid="!!editErr.wasted" /></div>
        </div>
        <div class="field"><label>Stok habis?</label><TriState v-model="edit.stockout" :disabled="edit.is_closed" /></div>
        <div class="field"><label>Catatan</label><input v-model="edit.note" class="input" maxlength="500" /></div>
        <div v-if="Object.keys(editErr).length" class="alert danger">{{ Object.values(editErr).join(' ') }}</div>
      </div>
      <template #footer>
        <button class="btn btn-ghost" @click="edit = null">Batal</button>
        <button class="btn btn-primary" @click="saveEdit"><Save :size="16" /> Simpan</button>
      </template>
    </Modal>

    <!-- Hapus -->
    <Modal v-if="toDelete" title="Hapus rekap ini?" @close="toDelete = null">
      <p>Rekap <b>{{ toDelete.menu_name }}</b> tanggal <b>{{ dayShort(toDelete.business_date) }}</b> akan dihapus. Data yang dihapus tidak bisa dikembalikan.</p>
      <template #footer>
        <button class="btn btn-ghost" @click="toDelete = null">Batal</button>
        <button class="btn btn-danger" @click="confirmDelete"><Trash2 :size="16" /> Hapus</button>
      </template>
    </Modal>

    <!-- Grid isi manual -->
    <Modal v-if="grid" title="Isi riwayat manual" subtitle="Isi per tanggal. Baris yang dibiarkan kosong tidak disimpan; angka kosong = tidak diketahui." wide @close="grid = false; router.replace({ query: {} })">
      <div class="row grid-ctl">
        <div class="field"><label>Menu</label>
          <select v-model="gMenu" class="input sm"><option v-for="m in auth.activeMenus" :key="m.id" :value="m.id">{{ m.name }}</option></select>
        </div>
        <div class="field"><label>Sampai tanggal</label><input v-model="gEnd" type="date" class="input sm" :max="auth.today" /></div>
        <div class="field"><label>Jumlah hari</label>
          <select v-model.number="gDays" class="input sm"><option :value="7">7</option><option :value="14">14</option><option :value="30">30</option><option :value="60">60</option></select>
        </div>
      </div>
      <div class="table-wrap gtable">
        <table class="table">
          <thead><tr><th>Tanggal</th><th>Tidak dijual</th><th class="r">Diproduksi</th><th class="r">Terjual</th><th class="r">Terbuang</th><th>Stok habis</th></tr></thead>
          <tbody>
            <tr v-for="r in gRows" :key="r.business_date" :class="{ bad: gErr[r.business_date] }">
              <td class="nowrap"><b>{{ dayShort(r.business_date) }}</b> <span class="muted small">{{ weekdayName(r.business_date).slice(0, 3) }}</span>
                <div v-if="gErr[r.business_date]" class="err-text">{{ Object.values(gErr[r.business_date])[0] }}</div></td>
              <td><input v-model="r.is_closed" type="checkbox" class="cb" aria-label="Tidak dijual" /></td>
              <td><NumField v-model="r.produced" small :disabled="r.is_closed" /></td>
              <td><NumField v-model="r.sold" small :disabled="r.is_closed" /></td>
              <td><NumField v-model="r.wasted" small :disabled="r.is_closed" /></td>
              <td><TriState v-model="r.stockout" small :disabled="r.is_closed" /></td>
            </tr>
          </tbody>
        </table>
      </div>
      <template #footer>
        <button class="btn btn-ghost" @click="grid = false; router.replace({ query: {} })">Batal</button>
        <button class="btn btn-primary" :disabled="gSaving" @click="saveGrid"><Save :size="16" /> {{ gSaving ? 'Menyimpan…' : 'Simpan semua' }}</button>
      </template>
    </Modal>
  </div>
</template>

<style scoped>
.kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 14px; margin-bottom: 14px; }
.kpi { display: flex; align-items: center; gap: 12px; padding: 14px 16px; }
.kpi div { display: flex; flex-direction: column; }
.kpi small { font-size: 0.76rem; color: var(--muted); font-weight: 600; }
.kpi b { font-size: 1.35rem; font-weight: 800; letter-spacing: -0.02em; }
.kpi em { font-style: normal; font-size: 0.78rem; color: var(--muted); font-weight: 600; letter-spacing: 0; }
.seg { display: inline-flex; background: var(--line); border-radius: 10px; padding: 3px; gap: 2px; height: 36px; }
.seg button { border: 0; background: transparent; font: inherit; font-size: 0.8rem; font-weight: 700; color: var(--muted); padding: 0 10px; border-radius: 8px; cursor: pointer; }
.seg button.on { background: var(--surface); color: var(--ink); box-shadow: var(--shadow-sm); }
.menu-cell { display: flex; align-items: center; gap: 10px; min-width: 0; }
.mn { font-weight: 650; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.hist { table-layout: fixed; min-width: 980px; }
.hist th.c, .hist td.c { text-align: center; }
.hist td { padding-top: 10px; padding-bottom: 10px; }
.hist tr.first td { border-top: 2px solid var(--line); }
.hist .grp:first-of-type tr.first td { border-top: 0; }
.hist tr.closed td { background: var(--surface-2); }
.date-cell { vertical-align: top; padding-top: 14px !important; }
.date-cell b { display: block; font-size: 0.86rem; }
.date-cell span { font-size: 0.78rem; color: var(--muted); }
.strong { font-weight: 800; }
.waste { color: var(--c-wasted); font-weight: 700; }
.closed-cell { color: var(--muted); font-size: 0.84rem; font-style: italic; }
.src { font-size: 0.76rem; font-weight: 700; color: var(--ink-2); }
.src.orange { color: var(--accent-700); }
.src.blue { color: var(--info); }
.av { width: 30px; height: 30px; border-radius: 9px; display: grid; place-items: center; font-size: 0.7rem; font-weight: 800; flex: none; }
.av.o { background: var(--accent-50); color: var(--accent-700); }
.av.g { background: var(--brand-50); color: var(--brand); }
@media (max-width: 1100px) { .kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
.filters { display: flex; gap: 12px; padding: 12px 14px; margin-bottom: 14px; flex-wrap: wrap; align-items: flex-end; }
.filters .field { min-width: 140px; }
.filters .grow { flex: 1; }
.search { position: relative; }
.search svg { position: absolute; left: 10px; top: 50%; transform: translateY(-50%); color: var(--muted); }
.search .input { padding-left: 32px; }
.nowrap { white-space: nowrap; }
.note-cell { max-width: 160px; color: var(--muted); font-size: 0.82rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.scan-card { margin-bottom: 14px; }
.grid-ctl { margin-bottom: 12px; align-items: flex-end; }
.grid-ctl .field { min-width: 150px; }
.gtable { max-height: 55vh; overflow-y: auto; border: 1px solid var(--line); border-radius: 12px; }
.gtable td { padding: 6px 10px; }
.gtable .input.sm { width: 92px; margin-left: auto; display: block; }
.gtable tr.bad { background: #fff6f5; }
.cb { width: 18px; height: 18px; accent-color: var(--brand); }
</style>
