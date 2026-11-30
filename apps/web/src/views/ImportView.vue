<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { UploadCloud, Download, FileSpreadsheet, CheckCircle2, AlertTriangle, Copy, RefreshCw, Plus, Link2, XCircle, Check, Table2, ChevronRight, Sparkles } from 'lucide-vue-next'
import { api, errMsg } from '../api/client'
import HelpTip from '../components/HelpTip.vue'
import MenuAvatar from '../components/MenuAvatar.vue'
import type { ImportItem, ImportSummary, Menu, Preview } from '../api/types'
import { useAuth } from '../stores/auth'
import { dateTime, num } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
const file = ref<File | null>(null)
const preview = ref<Preview | null>(null)
const mapping = ref<Record<string, string>>({})
const loading = ref(false)
const committing = ref(false)
const dupAction = ref<'skip' | 'replace'>('replace')
const result = ref<ImportSummary | null>(null)
const history = ref<ImportItem[]>([])
const drag = ref(false)
const rowFilter = ref<'all' | 'new' | 'dup' | 'err'>('all')
const aliasTarget = ref<Record<string, string>>({})

const FIELD_LABEL: Record<string, string> = {
  business_date: 'Tanggal *', menu_name: 'Nama menu *', sold: 'Terjual *', produced: 'Diproduksi', wasted: 'Terbuang', stockout: 'Stok habis', note: 'Catatan', category: 'Kategori menu',
}

async function loadHistory() {
  try { history.value = (await api.get<{ imports: ImportItem[] }>('/api/v1/imports')).imports } catch { /* abaikan */ }
}
onMounted(loadHistory)

function pick(e: Event) {
  const f = (e.target as HTMLInputElement).files?.[0]
  if (f) start(f)
}
function drop(e: DragEvent) {
  drag.value = false
  const f = e.dataTransfer?.files?.[0]
  if (f) start(f)
}
function start(f: File) {
  const ext = f.name.split('.').pop()?.toLowerCase() ?? ''
  if (ext === 'xls') {
    toast('Format .xls lama belum didukung. Simpan ulang ke .xlsx atau .csv.', 'error')
    return
  }
  if (!['csv', 'txt', 'xlsx'].includes(ext)) {
    toast('Format file harus Excel (.xlsx) atau CSV (.csv).', 'error')
    return
  }
  file.value = f
  mapping.value = {}
  result.value = null
  runPreview()
}

async function runPreview() {
  if (!file.value) return
  loading.value = true
  try {
    const fd = new FormData()
    fd.append('file', file.value)
    if (Object.keys(mapping.value).length) fd.append('mapping', JSON.stringify(mapping.value))
    preview.value = await api.upload<Preview>('/api/v1/imports/csv/preview', fd)
    mapping.value = { ...preview.value.mapping }
  } catch (e) {
    toast(errMsg(e), 'error')
    preview.value = null
  } finally {
    loading.value = false
  }
}

const step = computed(() => (result.value ? 3 : preview.value ? 2 : 1))
const STEPS = ['Unggah file', 'Periksa & petakan kolom', 'Simpan ke riwayat']

const rows = computed(() => (preview.value?.rows || []).filter((r) => {
  if (rowFilter.value === 'new') return !!r.new_menu
  if (rowFilter.value === 'dup') return r.duplicate
  if (rowFilter.value === 'err') return r.errors.length > 0
  return true
}))
const changedDupCount = computed(() => preview.value?.summary.duplicates_changed ?? (preview.value?.rows || []).filter((r) => !r.errors.length && r.duplicate && r.duplicate_changed).length)
const sameDupCount = computed(() => preview.value?.summary.duplicates_same ?? Math.max((preview.value?.summary.duplicates ?? 0) - changedDupCount.value, 0))
const newMenuRowCount = computed(() => (preview.value?.rows || []).filter((r) => r.new_menu).length)
/** Saran kategori untuk isian menu baru: kategori toko + kategori umum. */
const catOptions = computed(() => {
  const names = [...auth.categories.map((c) => c.name), 'Makanan', 'Minuman', 'Camilan']
  return names.filter((n, i) => names.findIndex((x) => x.toLowerCase() === n.toLowerCase()) === i)
})

async function commit() {
  if (!preview.value) return
  committing.value = true
  try {
    const r = await api.post<{ summary: ImportSummary }>(`/api/v1/imports/${preview.value.import_id}/commit`, {
      duplicate_action: dupAction.value,
      new_menus: preview.value.new_menus.map((m) => ({ name: m.name, category: m.category.trim() })),
    })
    result.value = r.summary
    toast(`Impor selesai: ${r.summary.created ?? 0} baru, ${r.summary.replaced ?? 0} diganti, ${r.summary.skipped ?? 0} dilewati.`)
    if (r.summary.menus_created) await auth.loadMenus()
    loadHistory()
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    committing.value = false
  }
}

function reset() {
  file.value = null
  preview.value = null
  result.value = null
  mapping.value = {}
}

async function addMenu(name: string) {
  try {
    await api.post<Menu>('/api/v1/menus', { name })
    await auth.loadMenus()
    toast(`Menu "${name}" ditambahkan.`)
    runPreview()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
async function addAlias(name: string) {
  const menuId = aliasTarget.value[name]
  if (!menuId) return
  try {
    await api.post(`/api/v1/menus/${menuId}/aliases`, { alias: name })
    await auth.loadMenus()
    toast(`"${name}" dijadikan alias.`)
    runPreview()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}

async function template(fmt: 'xlsx' | 'csv' = 'xlsx') {
  const name = fmt === 'xlsx' ? 'template-sajitepat.xlsx' : 'template-sajitepat.csv'
  const url = fmt === 'xlsx' ? '/api/v1/imports/csv/template?format=xlsx' : '/api/v1/imports/csv/template'
  try { await api.download(url, name) } catch (e) { toast(errMsg(e), 'error') }
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div class="title-help">
        <h1>Impor Excel / CSV</h1>
        <HelpTip
          title="Panduan Impor Excel / CSV"
          :items="[
            { label: 'Format file', text: 'Mendukung Excel (.xlsx) dan CSV (.csv pemisah koma atau titik koma).' },
            { label: 'Kolom wajib', text: 'Tanggal, nama menu (atau alias), dan terjual.' },
            { label: 'Kolom opsional', text: 'Diproduksi, terbuang, stok habis, catatan, dan kategori menu.' },
            { label: 'Pemetaan AI', text: 'Jika judul kolom tidak standar, AI membaca isi tabel untuk memetakan kolom & menyarankan kategori menu baru secara otomatis.' },
            { label: 'Kosong ≠ 0', text: 'Sel yang kosong dianggap tidak diketahui, bukan 0.' },
          ]"
        >
          <div class="sample">
            <table>
              <thead><tr><th>tanggal</th><th>menu</th><th>terjual</th><th>terbuang</th></tr></thead>
              <tbody>
                <tr><td>24/11/2026</td><td>Nasi Goreng</td><td>52</td><td>2</td></tr>
                <tr><td>24/11/2026</td><td>Soto Ayam</td><td>19</td><td>0</td></tr>
                <tr><td>25/11/2026</td><td>NG</td><td>48</td><td class="e"></td></tr>
              </tbody>
            </table>
          </div>
        </HelpTip>
      </div>
      <div class="row tpl-actions">
        <button class="btn btn-ghost" @click="template('xlsx')"><Download :size="17" /> Template Excel</button>
        <button class="btn btn-ghost" @click="template('csv')"><Download :size="17" /> Template CSV</button>
      </div>
    </div>

    <ol class="steps card">
      <li v-for="(t, i) in STEPS" :key="t" :class="{ done: step > i + 1 || (step === 3 && i === 2), on: step === i + 1 && !(step === 3 && i === 2) }">
        <span class="sn"><Check v-if="step > i + 1 || (step === 3 && i === 2)" :size="14" /><template v-else>{{ i + 1 }}</template></span>
        <span class="st">{{ t }}</span>
        <ChevronRight v-if="i < STEPS.length - 1" :size="16" class="sc" />
      </li>
    </ol>

    <!-- 1. Upload -->
    <section v-if="!preview" class="stack">
      <label class="drop card" :class="{ drag }" @dragover.prevent="drag = true" @dragleave="drag = false" @drop.prevent="drop">
        <input type="file" accept=".csv,.txt,.xlsx,text/csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" class="sr-only" @change="pick" />
        <span class="drop-ic"><UploadCloud :size="30" /></span>
        <b>{{ loading ? 'AI sedang membaca & memetakan file…' : 'Tarik file Excel (.xlsx) atau CSV ke sini atau klik untuk memilih' }}</b>
        <span class="muted small">Judul kolom bebas, AI membaca & mengisinya otomatis · Maks. 3.000 baris · 5 MB</span>
      </label>
      <RouterLink to="/riwayat?isi=1" class="alt card">
        <span class="icon-box" style="background: var(--brand-50); color: var(--brand)"><Table2 :size="18" /></span>
        <span><b>Isi tabel manual</b></span>
        <ChevronRight :size="18" />
      </RouterLink>
    </section>

    <!-- 2. Preview -->
    <template v-else>
      <section class="card file-bar">
        <div class="row">
          <FileSpreadsheet :size="20" style="color: var(--brand)" />
          <b>{{ preview.filename }}</b>
          <span class="badge">{{ preview.summary.total }} baris</span>
          <span class="badge green"><CheckCircle2 :size="12" /> {{ preview.summary.valid }} valid</span>
          <span v-if="preview.summary.invalid" class="badge red"><XCircle :size="12" /> {{ preview.summary.invalid }} bermasalah</span>
          <span v-if="preview.summary.duplicates" class="badge amber"><Copy :size="12" /> {{ preview.summary.duplicates }} sudah ada</span>
        </div>
        <button class="btn btn-ghost btn-sm" @click="reset">Ganti file</button>
      </section>

      <div v-if="result" class="alert ok result">
        <CheckCircle2 :size="18" />
        <div><b>Impor tersimpan.</b> {{ result.created ?? 0 }} rekap baru, {{ result.replaced ?? 0 }} diganti, {{ result.skipped ?? 0 }} dilewati.
          <template v-if="result.menus_created"> {{ result.menus_created }} menu baru<template v-if="result.categories_created"> &amp; {{ result.categories_created }} kategori baru</template> ditambahkan.</template>
          <RouterLink to="/riwayat">Lihat riwayat →</RouterLink></div>
      </div>

      <div class="grid grid-3 prev-grid">
        <section class="card">
          <div class="card-head">
            <div><h2>Pemetaan kolom</h2></div>
            <span v-if="preview.auto_mapped.length" class="badge green"><Sparkles :size="12" /> {{ preview.ai_source && preview.ai_source !== 'aturan' ? 'Diisi AI' : 'Otomatis' }}</span>
          </div>
          <div class="stack">
            <div v-for="(label, f) in FIELD_LABEL" :key="f" class="map-row">
              <span class="label">{{ label }} <Sparkles v-if="preview.auto_mapped.includes(f)" :size="12" class="auto-ic" aria-label="dikenali dari isi kolom" /></span>
              <select v-model="mapping[f]" class="input sm" :class="{ invalid: preview.missing_fields.includes(f) }" :disabled="!!result">
                <option value="">— tidak dipakai —</option>
                <option v-for="h in preview.headers" :key="h" :value="h">{{ h }}</option>
              </select>
            </div>
            <button class="btn btn-soft btn-sm" :disabled="loading || !!result" @click="runPreview"><RefreshCw :size="15" /> Terapkan pemetaan</button>
          </div>

          <template v-if="preview.new_menus.length">
            <hr class="divider" />
            <h3 class="new-title"><Sparkles :size="16" /> {{ preview.new_menus.length }} menu baru</h3>
            <datalist id="cat-options"><option v-for="c in catOptions" :key="c" :value="c" /></datalist>
            <div v-for="m in preview.new_menus" :key="m.name" class="unk">
              <b>{{ m.name }}</b>
              <input v-model="m.category" class="input sm" list="cat-options" maxlength="40" placeholder="Tanpa kategori" :disabled="!!result" :aria-label="`Kategori ${m.name}`" />
            </div>
          </template>

          <template v-if="preview.unknown_menus.length && !result">
            <hr class="divider" />
            <h3 class="warn-title"><AlertTriangle :size="16" /> Menu belum terdaftar</h3>
            <div v-for="n in preview.unknown_menus" :key="n" class="unk">
              <b>{{ n }}</b>
              <div class="row">
                <button class="btn btn-soft btn-sm" @click="addMenu(n)"><Plus :size="14" /> Menu baru</button>
                <select v-model="aliasTarget[n]" class="input sm alias-sel">
                  <option value="">alias dari…</option>
                  <option v-for="m in auth.activeMenus" :key="m.id" :value="m.id">{{ m.name }}</option>
                </select>
                <button class="btn btn-ghost btn-sm" :disabled="!aliasTarget[n]" @click="addAlias(n)"><Link2 :size="14" /></button>
              </div>
            </div>
          </template>
        </section>

        <section class="card pad-0 span-2">
          <div class="card-head pad">
            <h2>Pratinjau</h2>
            <div class="row filter-pills">
              <button type="button" class="pill-btn" :class="{ on: rowFilter === 'all' }" @click="rowFilter = 'all'">Semua ({{ preview.rows.length }})</button>
              <button v-if="newMenuRowCount" type="button" class="pill-btn" :class="{ on: rowFilter === 'new' }" @click="rowFilter = 'new'">Menu baru ({{ newMenuRowCount }})</button>
              <button v-if="preview.summary.duplicates" type="button" class="pill-btn" :class="{ on: rowFilter === 'dup' }" @click="rowFilter = 'dup'">Sudah ada ({{ preview.summary.duplicates }})</button>
              <button v-if="preview.summary.invalid" type="button" class="pill-btn" :class="{ on: rowFilter === 'err' }" @click="rowFilter = 'err'">Bermasalah ({{ preview.summary.invalid }})</button>
            </div>
          </div>
          <div class="table-wrap prev-table">
            <table class="table">
              <thead><tr><th>#</th><th>Tanggal</th><th>Menu</th><th class="r">Terjual</th><th class="r">Diproduksi</th><th class="r">Terbuang</th><th>Stok habis</th><th>Status</th></tr></thead>
              <tbody>
                <tr v-for="r in rows" :key="r.row_number" :class="{ bad: r.errors.length, dup: r.duplicate }">
                  <td class="muted">{{ r.row_number }}</td>
                  <td class="nowrap">{{ r.parsed?.business_date || r.raw[mapping.business_date] || '—' }}</td>
                  <td>
                    <div class="m-cell">
                      <MenuAvatar v-if="r.parsed?.menu_id" :menu-id="r.parsed.menu_id" :name="r.menu_name" :size="24" :radius="7" />
                      <span>{{ r.menu_name || '—' }}</span>
                    </div>
                  </td>
                  <td class="r num">{{ r.parsed ? num(r.parsed.sold) : r.raw[mapping.sold] }}</td>
                  <td class="r num">{{ r.parsed ? num(r.parsed.produced) : r.raw[mapping.produced] }}</td>
                  <td class="r num">{{ r.parsed ? num(r.parsed.wasted) : r.raw[mapping.wasted] }}</td>
                  <td>{{ r.parsed ? (r.parsed.stockout === null ? '—' : r.parsed.stockout ? 'Ya' : 'Tidak') : r.raw[mapping.stockout] }}</td>
                  <td>
                    <span v-if="r.errors.length" class="err-text">{{ r.errors.map((e) => e.message).join(' ') }}</span>
                    <template v-else-if="r.duplicate">
                      <span v-if="r.duplicate_changed" class="badge amber">Angka berubah</span>
                      <span v-else class="badge">Sama · dilewati</span>
                      <small v-if="r.duplicate_changed && r.existing_record" class="muted diff-note">Sebelumnya: Terjual {{ num(r.existing_record.sold) }}</small>
                    </template>
                    <span v-else-if="r.new_menu" class="badge blue">Menu baru</span>
                    <span v-else class="badge green">Siap</span>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>
      </div>

      <section v-if="!result" class="card commit">
        <div>
          <h3>Simpan {{ preview.summary.valid }} baris valid</h3>
          <p class="muted small">Baris bermasalah tidak disimpan. Perbaiki di file lalu unggah ulang bila perlu.</p>
        </div>
        <div v-if="changedDupCount > 0" class="dup-choice">
          <span class="label">{{ changedDupCount }} data bertanggal sama angkanya berubah<template v-if="sameDupCount > 0"> ({{ sameDupCount }} data sama otomatis dilewati)</template>:</span>
          <label class="check"><input v-model="dupAction" type="radio" value="replace" /> Perbarui yang berubah (menimpa data lama di tanggal itu)</label>
          <label class="check"><input v-model="dupAction" type="radio" value="skip" /> Lewati semua (pertahankan data lama, hanya tambah yang baru)</label>
        </div>
        <div v-else-if="sameDupCount > 0" class="dup-choice">
          <span class="muted small">{{ sameDupCount }} data bertanggal sama angkanya persis sama dan otomatis dilewati.</span>
        </div>
        <button class="btn btn-primary" :disabled="committing || !preview.summary.valid" @click="commit">
          <CheckCircle2 :size="17" /> {{ committing ? 'Menyimpan…' : 'Konfirmasi & simpan' }}
        </button>
      </section>
    </template>

    <section v-if="history.length" class="card pad-0 hist">
      <div class="card-head pad"><h2>Riwayat impor</h2></div>
      <div class="table-wrap">
        <table class="table">
          <thead><tr><th>Waktu</th><th>File</th><th>Status</th><th class="r">Baru</th><th class="r">Diganti</th><th class="r">Dilewati</th></tr></thead>
          <tbody>
            <tr v-for="h in history" :key="h.id">
              <td class="nowrap">{{ dateTime(h.created_at) }}</td>
              <td>{{ h.filename }}</td>
              <td><span class="badge" :class="{ green: h.status === 'committed', amber: h.status === 'preview' }">{{ h.status === 'committed' ? 'Tersimpan' : h.status === 'preview' ? 'Belum dikonfirmasi' : 'Dibatalkan' }}</span></td>
              <td class="r num">{{ h.summary.created ?? '—' }}</td>
              <td class="r num">{{ h.summary.replaced ?? '—' }}</td>
              <td class="r num">{{ h.summary.skipped ?? '—' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
  </div>
</template>

<style scoped>
.drop {
  display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; text-align: center; min-height: 230px; cursor: pointer;
  border: 2px dashed #d9d0c0; background: var(--surface-2); box-shadow: none; transition: border-color 0.15s, background 0.15s;
}
.drop:hover, .drop.drag { border-color: var(--brand); background: var(--brand-50); }
.drop-ic { width: 64px; height: 64px; border-radius: 20px; background: var(--surface); display: grid; place-items: center; color: var(--brand); box-shadow: var(--shadow); margin-bottom: 6px; }
.steps { list-style: none; margin: 0 0 16px; padding: 12px 18px; display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
.steps li { display: flex; align-items: center; gap: 10px; color: var(--muted); font-size: 0.88rem; font-weight: 650; }
.sn { width: 28px; height: 28px; border-radius: 50%; display: grid; place-items: center; background: var(--line); color: var(--muted); font-weight: 800; font-size: 0.8rem; }
.steps li.on { color: var(--ink); }
.steps li.on .sn { background: var(--brand); color: #fff; box-shadow: 0 0 0 4px var(--brand-50); }
.steps li.done { color: var(--brand-700); }
.steps li.done .sn { background: var(--brand-50); color: var(--brand); }
.sc { color: var(--line-strong); margin: 0 6px; }
.alt { display: flex; align-items: center; gap: 14px; padding: 16px 18px; text-decoration: none !important; color: inherit; }
.alt span:not(.icon-box) { display: flex; flex-direction: column; flex: 1; }
.alt b { font-size: 0.92rem; }
a.alt:hover { border-color: var(--line-strong); }
a.alt svg:last-child { color: var(--muted); }
@media (max-width: 860px) { .sc { display: none; } }
.file-bar { display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 12px 16px; margin-bottom: 14px; flex-wrap: wrap; }
.result { margin-bottom: 14px; }
.prev-grid { margin-bottom: 14px; align-items: start; }
.map-row { display: grid; grid-template-columns: 110px 1fr; gap: 8px; align-items: center; }
.warn-title { display: flex; gap: 6px; align-items: center; color: var(--warn); margin-bottom: 4px; }
.unk { padding: 10px 0; border-bottom: 1px solid var(--line-2); display: flex; flex-direction: column; gap: 6px; }
.alias-sel { width: 130px; }
.pad { padding: 16px 18px 6px; }
.prev-table { max-height: 520px; overflow-y: auto; }
.prev-table tr.bad { background: #fff6f5; }
.prev-table tr.dup { background: #fffaf0; }
.nowrap { white-space: nowrap; }
.commit { display: flex; gap: 20px; align-items: center; justify-content: space-between; flex-wrap: wrap; margin-bottom: 14px; position: sticky; bottom: 12px; border-color: var(--brand-100); }
.dup-choice { display: flex; flex-direction: column; gap: 4px; }
.hist { margin-top: 18px; }
.sample { border: 1px solid var(--line); border-radius: 12px; overflow: hidden; }
.sample table { width: 100%; border-collapse: collapse; font-size: 0.78rem; }
.sample th { background: var(--brand-50); color: var(--brand-700); font-weight: 750; text-align: left; padding: 7px 10px; font-family: ui-monospace, monospace; }
.sample td { white-space: nowrap; padding: 7px 10px; border-top: 1px solid var(--line-2); font-family: ui-monospace, monospace; color: var(--ink-2); }
.sample td.e { background: repeating-linear-gradient(45deg, transparent, transparent 4px, var(--line-2) 4px, var(--line-2) 6px); }
.new-title { display: flex; align-items: center; gap: 6px; color: var(--brand-700); margin-bottom: 4px; }
.auto-ic { color: var(--accent); vertical-align: -1px; }
.badge.blue { background: var(--info-50); color: var(--info); }
.tpl-actions { gap: 8px; flex-wrap: wrap; }
.m-cell { display: flex; align-items: center; gap: 8px; }
.filter-pills { gap: 6px; flex-wrap: wrap; }
.pill-btn { border: 1px solid var(--line); background: var(--surface); color: var(--ink-2); border-radius: 99px; padding: 5px 11px; font-size: 0.78rem; font-weight: 650; cursor: pointer; }
.pill-btn.on { background: var(--brand); border-color: var(--brand); color: #fff; }
.diff-note { display: block; margin-top: 2px; font-size: 0.75rem; }
</style>
