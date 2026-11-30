<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import {
  Camera, UploadCloud, Sparkles, CheckCircle2, AlertTriangle, Trash2, Check,
  X, Eye, RotateCcw, Plus, Loader2,
} from 'lucide-vue-next'
import NumField from '../components/NumField.vue'
import TriState from '../components/TriState.vue'
import Modal from '../components/Modal.vue'
import HelpTip from '../components/HelpTip.vue'
import MenuAvatar from '../components/MenuAvatar.vue'
import { api, ApiError, errMsg } from '../api/client'
import type { DraftRow, ExistingSnapshot, LedgerScan, ScanConfig } from '../api/types'
import { useAuth } from '../stores/auth'
import { dateTime } from '../lib/format'
import { toast } from '../lib/toast'

interface EditableRow {
  index: number
  page: number
  rawText: string
  menuText: string | null
  menuSelect: string
  newMenuName: string
  newCategory: string
  hasNewSuggestion: boolean
  businessDate: string
  produced: number | null
  sold: number | null
  wasted: number | null
  stockout: boolean | null
  include: boolean
  duplicate: boolean
  origMenuId: string | null
  origDate: string | null
  existingRecord: ExistingSnapshot | null
  needsReview: boolean
  issues: string[]
}

const ISSUE_LABEL: Record<string, string> = {
  menu_dari_alias: 'Dari alias',
  menu_tidak_dikenal: 'Menu belum terdaftar',
  menu_baru: 'Menu baru',
  menu_perlu_konfirmasi: 'Menu perlu dicek',
  menu_kosong: 'Menu kosong',
  tanggal_kosong: 'Tanggal kosong',
  tanggal_tidak_valid: 'Tanggal tidak valid',
  tahun_diasumsikan: 'Tahun diasumsikan (tidak tertulis di catatan)',
  terjual_kosong: 'Terjual kosong',
  sudah_ada_rekap: 'Sudah ada rekap',
  sisa_bukan_buang: '"Sisa" ≠ terbuang',
  nominal_rupiah: 'Nominal rupiah, bukan porsi',
  angka_di_luar_batas: 'Angka di luar batas',
}

const STATUS_BADGE: Record<string, [string, string]> = {
  processing: ['Diproses', 'amber'],
  needs_review: ['Perlu tinjauan', 'blue'],
  confirmed: ['Tersimpan', 'green'],
  failed: ['Gagal', 'red'],
  discarded: ['Dibatalkan', ''],
}

const auth = useAuth()
const config = ref<ScanConfig | null>(null)
const scans = ref<LedgerScan[]>([])
const loadingList = ref(true)

const queued = ref<{ file: File; url: string }[]>([])
const drag = ref(false)
const fileInput = ref<HTMLInputElement | null>(null)

const consent = ref(false)
const askConsent = ref(false)

const phase = ref<'uploading' | 'processing' | null>(null)
const progress = ref({ done: 0, total: 0 })
const error = ref('')

const activeScan = ref<LedgerScan | null>(null)
const draftRows = ref<EditableRow[]>([])
const rowFilter = ref<'all' | 'new' | 'dup' | 'review'>('all')
const dupAction = ref<'skip' | 'replace'>('replace')
const confirming = ref(false)
const rowErrors = ref<Record<string, string>>({})
const confirmResult = ref<{ created: number; replaced: number; skipped: number; menus_created?: number; categories_created?: number } | null>(null)

const imageUrls = ref<Record<number, string>>({})
const activePage = ref(1)
const zoomOpen = ref(false)

let pollTimer: number | null = null

const maxPages = computed(() => config.value?.max_pages ?? 10)
const maxUploadMb = computed(() => config.value?.max_upload_mb ?? 10)
const quotaLeft = computed(() => Math.max(0, (config.value?.daily_limit ?? 0) - (config.value?.used_last_24h ?? 0)))
const canAdd = computed(() => Math.max(0, Math.min(maxPages.value, quotaLeft.value) - queued.value.length))

const catOptions = computed(() => {
  const names = [...auth.categories.map((c) => c.name), 'Makanan', 'Minuman', 'Camilan']
  return names.filter((n, i) => names.findIndex((x) => x.toLowerCase() === n.toLowerCase()) === i)
})

function isRowDuplicate(r: EditableRow): boolean {
  return r.duplicate && !!r.origMenuId && r.menuSelect === r.origMenuId && r.businessDate === r.origDate
}
function isRowSame(r: EditableRow): boolean {
  if (!isRowDuplicate(r) || !r.existingRecord) return false
  const e = r.existingRecord
  return r.produced === e.produced && r.sold === e.sold && r.wasted === e.wasted && r.stockout === e.stockout && !e.is_closed
}
function isRowChanged(r: EditableRow): boolean {
  return isRowDuplicate(r) && !isRowSame(r)
}

const shownDraftRows = computed(() => draftRows.value.filter((r) => {
  if (rowFilter.value === 'new') return r.menuSelect === '__new__'
  if (rowFilter.value === 'dup') return isRowDuplicate(r)
  if (rowFilter.value === 'review') return r.needsReview
  return true
}))
const selectedRows = computed(() => draftRows.value.filter((r) => r.include))
const changedDupCount = computed(() => selectedRows.value.filter((r) => isRowChanged(r)).length)
const sameDupCount = computed(() => draftRows.value.filter((r) => isRowSame(r)).length)
const newDraftCount = computed(() => draftRows.value.filter((r) => r.menuSelect === '__new__').length)
const dupDraftCount = computed(() => draftRows.value.filter((r) => isRowDuplicate(r)).length)
const reviewDraftCount = computed(() => draftRows.value.filter((r) => r.needsReview).length)
const hasPendingReview = computed(() => scans.value.some((s) => s.status === 'needs_review'))

function revokeImages() {
  Object.values(imageUrls.value).forEach((u) => URL.revokeObjectURL(u))
  imageUrls.value = {}
}

onBeforeUnmount(() => {
  if (pollTimer) window.clearInterval(pollTimer)
  queued.value.forEach((q) => URL.revokeObjectURL(q.url))
  revokeImages()
})

async function loadAll() {
  loadingList.value = true
  try {
    const [cfg, list] = await Promise.all([
      api.get<ScanConfig>('/api/v1/ledger-scans/config'),
      api.get<{ scans: LedgerScan[] }>('/api/v1/ledger-scans'),
    ])
    config.value = cfg
    scans.value = list.scans
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    loadingList.value = false
  }
}

onMounted(loadAll)

function addFiles(fileList: FileList | null) {
  if (!fileList?.length) return
  if (config.value && !config.value.enabled) {
    toast('Fitur scan AI sedang tidak aktif.', 'error')
    return
  }
  if (canAdd.value <= 0) {
    toast(quotaLeft.value <= queued.value.length ? 'Kuota scan harian sudah habis.' : `Maksimal ${maxPages.value} foto per scan.`, 'error')
    return
  }
  const allowed = ['image/jpeg', 'image/png', 'image/webp']
  const maxBytes = maxUploadMb.value * 1024 * 1024
  let skipped = 0
  for (const f of Array.from(fileList)) {
    if (queued.value.length >= Math.min(maxPages.value, quotaLeft.value)) {
      skipped++
      continue
    }
    if (!allowed.includes(f.type)) {
      toast(`${f.name}: harus JPG, PNG, atau WEBP.`, 'error')
      continue
    }
    if (f.size > maxBytes) {
      toast(`${f.name}: ukuran melebihi ${maxUploadMb.value} MB.`, 'error')
      continue
    }
    queued.value.push({ file: f, url: URL.createObjectURL(f) })
  }
  if (skipped > 0) toast(`Sebagian foto dilewati karena batas ${maxPages.value} halaman / kuota.`, 'error')
  error.value = ''
}

function onPick(e: Event) {
  const el = e.target as HTMLInputElement
  addFiles(el.files)
  el.value = ''
}

function onDrop(e: DragEvent) {
  drag.value = false
  addFiles(e.dataTransfer?.files ?? null)
}

function removeQueued(idx: number) {
  const [item] = queued.value.splice(idx, 1)
  if (item) URL.revokeObjectURL(item.url)
}

function startProcess() {
  if (!queued.value.length) return
  if (!consent.value) {
    askConsent.value = true
    return
  }
  void processScan()
}

function acceptConsent() {
  consent.value = true
  askConsent.value = false
  void processScan()
}

async function processScan() {
  if (!queued.value.length) return
  error.value = ''
  confirmResult.value = null
  phase.value = 'uploading'
  progress.value = { done: 0, total: queued.value.length }
  try {
    const fd = new FormData()
    fd.append('consent', 'true')
    for (const q of queued.value) fd.append('image', q.file, q.file.name)
    const created = await api.upload<LedgerScan>('/api/v1/ledger-scans', fd)
    queued.value.forEach((q) => URL.revokeObjectURL(q.url))
    queued.value = []
    watchScan(created.id, created.page_count ?? progress.value.total)
  } catch (e) {
    phase.value = null
    error.value = errMsg(e)
  }
}

function watchScan(id: string, total: number) {
  phase.value = 'processing'
  progress.value = { done: 0, total }
  if (pollTimer) window.clearInterval(pollTimer)
  pollTimer = window.setInterval(async () => {
    try {
      const s = await api.get<LedgerScan>(`/api/v1/ledger-scans/${id}`)
      if (s.status === 'processing') {
        progress.value = { done: s.pages_done ?? 0, total: s.page_count ?? total }
        return
      }
      if (pollTimer) {
        window.clearInterval(pollTimer)
        pollTimer = null
      }
      phase.value = null
      if (s.status === 'needs_review') {
        await openReview(s)
      } else {
        error.value = s.error_message || 'Foto tidak dapat dibaca.'
      }
      void loadAll()
    } catch {
      // Lanjutkan polling bila koneksi sempat terganggu
    }
  }, 2500)
}

function toEditable(r: DraftRow): EditableRow {
  const isNew = !r.menu_id && !!r.new_menu
  const sameExact = r.duplicate && !!r.existing_record && !r.duplicate_changed
  return {
    index: r.index,
    page: r.page ?? 1,
    rawText: r.raw_text || '',
    menuText: r.menu_text,
    menuSelect: r.menu_id ? r.menu_id : isNew ? '__new__' : '',
    newMenuName: r.new_menu?.name || r.menu_text || '',
    newCategory: r.new_menu?.category || '',
    hasNewSuggestion: isNew,
    businessDate: r.business_date || auth.today,
    produced: r.produced,
    sold: r.sold,
    wasted: r.wasted,
    stockout: r.stockout,
    include: !sameExact,
    duplicate: r.duplicate,
    origMenuId: r.menu_id,
    origDate: r.business_date,
    existingRecord: r.existing_record ?? null,
    needsReview: r.needs_review,
    issues: r.issues || [],
  }
}

async function openReview(scan: LedgerScan) {
  revokeImages()
  activeScan.value = scan
  confirmResult.value = null
  rowErrors.value = {}
  rowFilter.value = 'all'
  dupAction.value = 'replace'
  draftRows.value = (scan.rows || []).map(toEditable)
  activePage.value = 1

  if (scan.has_image) {
    const pages = scan.page_count ?? 1
    for (let p = 1; p <= pages; p++) {
      api.fetchImageUrl(`/api/v1/ledger-scans/${scan.id}/image?page=${p}`)
        .then((url) => { imageUrls.value = { ...imageUrls.value, [p]: url } })
        .catch(() => {})
    }
  }
}

function closeReview() {
  revokeImages()
  activeScan.value = null
  draftRows.value = []
}

async function discardScan(id: string) {
  try {
    await api.del(`/api/v1/ledger-scans/${id}`)
    if (activeScan.value?.id === id) closeReview()
    toast('Hasil scan dibuang.')
    await loadAll()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}

async function confirmScan() {
  if (!activeScan.value) return
  const chosen = selectedRows.value
  if (!chosen.length) return
  for (const r of chosen) {
    const hasMenu = r.menuSelect === '__new__' ? !!r.newMenuName.trim() : !!r.menuSelect
    if (!hasMenu || !r.businessDate || r.sold === null) {
      toast('Lengkapi menu, tanggal, dan jumlah terjual pada baris yang dipilih.', 'error')
      return
    }
  }
  confirming.value = true
  rowErrors.value = {}
  try {
    const payload = {
      duplicate_action: dupAction.value,
      rows: chosen.map((r) => ({
        index: r.index,
        menu_id: r.menuSelect === '__new__' ? '' : r.menuSelect,
        ...(r.menuSelect === '__new__' ? { new_menu_name: r.newMenuName.trim(), category: r.newCategory.trim() } : {}),
        business_date: r.businessDate,
        sold: r.sold,
        produced: r.produced,
        wasted: r.wasted,
        stockout: r.stockout,
      })),
    }
    const res = await api.post<{ created: number; replaced: number; skipped: number; menus_created?: number; categories_created?: number }>(
      `/api/v1/ledger-scans/${activeScan.value.id}/confirm`,
      payload,
    )
    if ((res.menus_created ?? 0) > 0) await auth.loadMenus()
    confirmResult.value = res
    closeReview()
    toast('Hasil scan disimpan ke riwayat.')
    await loadAll()
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) rowErrors.value = e.fields
    toast(errMsg(e), 'error')
  } finally {
    confirming.value = false
  }
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div class="title-help">
        <h1>Scan Buku</h1>
        <HelpTip
          title="Panduan Scan Buku"
          :items="[
            { label: 'Foto jelas', text: 'Pastikan tulisan terbaca, cukup cahaya, tidak buram, dan tegak dari atas (bisa unggah hingga 10 halaman sekaligus).' },
            { label: 'Pembacaan AI', text: 'AI membaca tanggal, nama menu, diproduksi, terjual, terbuang, stok habis, serta menyarankan kategori untuk menu baru.' },
            { label: 'Tinjau sebelum simpan', text: 'Semua hasil AI berbentuk draf dan selalu bisa Anda periksa atau koreksi sebelum masuk ke riwayat.' },
          ]"
        />
      </div>
      <div v-if="config" class="quota badge" :class="quotaLeft > 0 ? 'green' : 'red'">
        <Sparkles :size="13" /> Sisa kuota {{ quotaLeft }}/{{ config.daily_limit }} halaman
      </div>
    </div>

    <div v-if="config && !config.enabled" class="alert danger">
      Fitur scan gambar AI belum aktif di server.
    </div>

    <div v-if="error" class="alert danger">{{ error }}</div>

    <div v-if="confirmResult" class="alert ok result">
      <CheckCircle2 :size="18" />
      <div>
        <b>Data tersimpan.</b>
        {{ confirmResult.created }} baru, {{ confirmResult.replaced }} diganti, {{ confirmResult.skipped }} dilewati.
        <template v-if="confirmResult.menus_created">
          {{ confirmResult.menus_created }} menu baru<template v-if="confirmResult.categories_created"> &amp; {{ confirmResult.categories_created }} kategori</template> ditambahkan.
        </template>
        <RouterLink to="/riwayat">Lihat riwayat →</RouterLink>
      </div>
    </div>

    <!-- Mode Tinjauan Hasil Scan -->
    <template v-if="activeScan">
      <section class="card review-bar">
        <div class="row">
          <span class="badge blue">Draf</span>
          <b>{{ draftRows.length }} baris terbaca</b>
          <span v-if="activeScan.duration_ms" class="muted small">{{ Math.round(activeScan.duration_ms / 1000) }} dtk</span>
        </div>
        <div class="row">
          <button class="btn btn-ghost btn-sm" @click="closeReview">Kembali</button>
          <button class="btn btn-ghost btn-sm danger-text" @click="discardScan(activeScan.id)"><Trash2 :size="15" /> Buang</button>
        </div>
      </section>

      <div v-if="activeScan.page_errors?.length" class="alert danger" style="margin-bottom: 14px">
        {{ activeScan.page_errors.join(' · ') }}
      </div>

      <datalist id="scan-cats">
        <option v-for="c in catOptions" :key="c" :value="c" />
      </datalist>

      <div class="review-grid" :class="{ 'no-img': !activeScan.has_image }">
        <!-- Pratinjau Foto -->
        <section v-if="activeScan.has_image" class="card img-panel">
          <div class="card-head">
            <h2>Foto ({{ activePage }}/{{ activeScan.page_count ?? 1 }})</h2>
            <button v-if="imageUrls[activePage]" class="btn btn-ghost btn-sm" @click="zoomOpen = true"><Eye :size="15" /> Perbesar</button>
          </div>
          <div v-if="(activeScan.page_count ?? 1) > 1" class="page-tabs">
            <button
              v-for="p in activeScan.page_count"
              :key="p"
              type="button"
              class="btn btn-sm"
              :class="activePage === p ? 'btn-primary' : 'btn-ghost'"
              @click="activePage = p"
            >
              Hal. {{ p }}
            </button>
          </div>
          <div class="img-box">
            <img v-if="imageUrls[activePage]" :src="imageUrls[activePage]" alt="Foto buku catatan" @click="zoomOpen = true" />
            <div v-else class="img-empty"><Loader2 :size="20" class="spin-ic" /></div>
          </div>
        </section>

        <!-- Daftar Baris Hasil AI -->
        <section class="stack">
          <div v-if="!draftRows.length" class="card empty-rows">
            <AlertTriangle :size="22" />
            <b>Tidak ada baris yang terbaca</b>
            <button class="btn btn-ghost btn-sm" @click="discardScan(activeScan.id)"><RotateCcw :size="15" /> Coba foto lain</button>
          </div>

          <div v-if="draftRows.length" class="row filter-pills">
            <button type="button" class="pill-btn" :class="{ on: rowFilter === 'all' }" @click="rowFilter = 'all'">Semua ({{ draftRows.length }})</button>
            <button v-if="newDraftCount" type="button" class="pill-btn" :class="{ on: rowFilter === 'new' }" @click="rowFilter = 'new'">Menu baru ({{ newDraftCount }})</button>
            <button v-if="dupDraftCount" type="button" class="pill-btn" :class="{ on: rowFilter === 'dup' }" @click="rowFilter = 'dup'">Sudah ada ({{ dupDraftCount }})</button>
            <button v-if="reviewDraftCount" type="button" class="pill-btn" :class="{ on: rowFilter === 'review' }" @click="rowFilter = 'review'">Perlu dicek ({{ reviewDraftCount }})</button>
          </div>

          <article v-for="r in shownDraftRows" :key="r.index" class="card draft-row" :class="{ off: !r.include, warn: r.needsReview && r.include }">
            <div class="dr-top">
              <label class="check">
                <input v-model="r.include" type="checkbox" />
                <MenuAvatar v-if="r.menuSelect && r.menuSelect !== '__new__'" :menu-id="r.menuSelect" :name="auth.menus.find((m) => m.id === r.menuSelect)?.name || r.menuText || ''" :size="26" :radius="7" />
                <b>Baris {{ r.index + 1 }}</b>
                <span v-if="(activeScan.page_count ?? 1) > 1" class="muted small">· Hal. {{ r.page }}</span>
              </label>
              <div class="dr-badges">
                <span v-if="r.menuSelect === '__new__'" class="badge green">Menu baru</span>
                <span v-if="isRowChanged(r)" class="badge amber">Angka berubah (sebelumnya: terjual {{ r.existingRecord?.sold ?? '—' }})</span>
                <span v-else-if="isRowSame(r)" class="badge">Sama · dilewati</span>
                <span v-for="is in r.issues.filter((x) => x !== 'menu_baru' && x !== 'sudah_ada_rekap')" :key="is" class="badge orange">
                  {{ ISSUE_LABEL[is] || is }}
                </span>
              </div>
            </div>

            <div v-if="r.rawText" class="raw-line">{{ r.rawText }}</div>

            <div class="dr-fields">
              <div class="field">
                <label>Menu</label>
                <select v-model="r.menuSelect" class="input sm" :disabled="!r.include">
                  <option value="">— pilih menu —</option>
                  <option value="__new__">+ Menu baru: {{ r.newMenuName || r.menuText || 'Menu baru' }}</option>
                  <option v-for="m in auth.activeMenus" :key="m.id" :value="m.id">{{ m.name }}</option>
                </select>
              </div>
              <div class="field">
                <label>Tanggal</label>
                <input v-model="r.businessDate" type="date" class="input sm" :max="auth.today" :disabled="!r.include" />
              </div>
            </div>

            <div v-if="r.menuSelect === '__new__'" class="new-menu-box">
              <div class="field">
                <label>Nama menu baru</label>
                <input v-model="r.newMenuName" class="input sm" maxlength="80" :disabled="!r.include" />
              </div>
              <div class="field">
                <label>Kategori (saran AI)</label>
                <input v-model="r.newCategory" class="input sm" list="scan-cats" maxlength="40" placeholder="Tanpa kategori" :disabled="!r.include" />
              </div>
            </div>

            <div class="dr-nums">
              <NumField v-model="r.produced" label="Diproduksi" :disabled="!r.include" />
              <NumField v-model="r.sold" label="Terjual *" :disabled="!r.include" />
              <NumField v-model="r.wasted" label="Terbuang" :disabled="!r.include" />
              <div class="field">
                <label>Stok habis</label>
                <TriState v-model="r.stockout" small :disabled="!r.include" />
              </div>
            </div>
          </article>

          <div v-if="Object.keys(rowErrors).length" class="alert danger">
            {{ Object.values(rowErrors).join(' ') }}
          </div>

          <section v-if="draftRows.length" class="card confirm-bar">
            <div v-if="changedDupCount > 0" class="dup-opt">
              <span>{{ changedDupCount }} data bertanggal sama angkanya berubah:</span>
              <div class="row">
                <label class="radio"><input v-model="dupAction" type="radio" value="replace" /> Perbarui yang berubah</label>
                <label class="radio"><input v-model="dupAction" type="radio" value="skip" /> Lewati</label>
              </div>
            </div>
            <div v-else-if="sameDupCount > 0" class="muted small">
              {{ sameDupCount }} data sama persis dengan riwayat (otomatis dilewati).
            </div>
            <button class="btn btn-primary" :disabled="confirming || !selectedRows.length" @click="confirmScan">
              <Check :size="17" /> {{ confirming ? 'Menyimpan…' : `Simpan ${selectedRows.length} baris ke riwayat` }}
            </button>
          </section>
        </section>
      </div>
    </template>

    <!-- Mode Unggah Foto -->
    <template v-else>
      <section v-if="phase" class="card processing">
        <Loader2 :size="28" class="spin-ic" />
        <b>{{ phase === 'uploading' ? 'Mengunggah foto…' : 'AI sedang membaca catatan…' }}</b>
        <span v-if="phase === 'processing' && progress.total > 0" class="muted small">
          {{ progress.done }} dari {{ progress.total }} halaman
        </span>
      </section>

      <section v-else class="stack">
        <div
          class="drop card"
          :class="{ drag }"
          @dragover.prevent="drag = true"
          @dragleave="drag = false"
          @drop.prevent="onDrop"
          @click="fileInput?.click()"
        >
          <input ref="fileInput" type="file" accept="image/jpeg,image/png,image/webp" multiple class="sr-only" @change="onPick" />
          <span class="drop-ic"><Camera :size="30" /></span>
          <b>Pilih atau tarik foto buku catatan ke sini</b>
          <span class="muted small">JPG, PNG, WEBP · maks. {{ maxPages }} foto · {{ maxUploadMb }} MB/foto</span>
        </div>

        <section v-if="queued.length" class="card queue-card">
          <div class="card-head">
            <h2>{{ queued.length }} foto siap diproses</h2>
            <button v-if="canAdd > 0" type="button" class="btn btn-ghost btn-sm" @click="fileInput?.click()"><Plus :size="15" /> Tambah foto</button>
          </div>
          <div class="thumbs">
            <div v-for="(q, i) in queued" :key="q.url" class="thumb">
              <img :src="q.url" :alt="q.file.name" />
              <span class="pg-num">{{ i + 1 }}</span>
              <button type="button" class="rm" aria-label="Hapus foto" @click="removeQueued(i)"><X :size="13" /></button>
            </div>
          </div>
          <div class="row end">
            <button type="button" class="btn btn-primary" @click="startProcess"><Sparkles :size="17" /> Proses dengan AI</button>
          </div>
        </section>
      </section>

      <!-- Riwayat Scan -->
      <section v-if="scans.length && !loadingList" class="card pad-0 hist-card">
        <div class="card-head pad"><h2>Riwayat scan</h2></div>
        <div class="table-wrap">
          <table class="table hist-table" :class="{ 'has-act': hasPendingReview }">
            <colgroup>
              <col class="col-time" />
              <col class="col-status" />
              <col class="col-num" />
              <col class="col-num" />
              <col v-if="hasPendingReview" class="col-act" />
            </colgroup>
            <thead><tr><th>Waktu</th><th class="c">Status</th><th class="c">Halaman</th><th class="c">Baris</th><th v-if="hasPendingReview" class="r">Aksi</th></tr></thead>
            <tbody>
              <tr v-for="s in scans" :key="s.id">
                <td class="nowrap">{{ dateTime(s.created_at) }}</td>
                <td class="c">
                  <span class="badge" :class="STATUS_BADGE[s.status]?.[1]">{{ STATUS_BADGE[s.status]?.[0] || s.status }}</span>
                  <span v-if="s.error_message" class="muted small err-note"> {{ s.error_message }}</span>
                </td>
                <td class="c num">{{ s.page_count ?? 1 }}</td>
                <td class="c num">{{ s.rows.length }}</td>
                <td v-if="hasPendingReview" class="r nowrap">
                  <button v-if="s.status === 'needs_review'" class="btn btn-soft btn-sm" @click="openReview(s)">Tinjau</button>
                  <button v-if="s.status === 'needs_review'" class="btn btn-ghost btn-icon btn-sm" aria-label="Buang" @click="discardScan(s.id)"><Trash2 :size="15" /></button>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>
    </template>

    <!-- Persetujuan AI -->
    <Modal v-if="askConsent" title="Proses foto dengan AI" @close="askConsent = false">
      <p>Foto yang dipilih akan dikirim ke layanan AI untuk membaca menu, tanggal, dan jumlah porsi. Hasil tetap Anda periksa sebelum disimpan.</p>
      <template #footer>
        <button class="btn btn-ghost" @click="askConsent = false">Batal</button>
        <button class="btn btn-primary" @click="acceptConsent"><UploadCloud :size="16" /> Lanjutkan</button>
      </template>
    </Modal>

    <!-- Perbesar Foto -->
    <Modal v-if="zoomOpen && imageUrls[activePage]" :title="`Foto halaman ${activePage}`" wide @close="zoomOpen = false">
      <img class="zoom-img" :src="imageUrls[activePage]" alt="Foto halaman buku" />
    </Modal>
  </div>
</template>

<style scoped>
.quota { padding: 6px 12px; font-size: 0.8rem; }
.result { margin-bottom: 14px; }
.drop {
  display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px; text-align: center;
  min-height: 220px; cursor: pointer; border: 2px dashed #d9d0c0; background: var(--surface-2); box-shadow: none;
  transition: border-color 0.15s, background 0.15s;
}
.drop:hover, .drop.drag { border-color: var(--brand); background: var(--brand-50); }
.drop-ic { width: 64px; height: 64px; border-radius: 20px; background: var(--surface); display: grid; place-items: center; color: var(--brand); box-shadow: var(--shadow); margin-bottom: 4px; }

.processing {
  display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px;
  min-height: 220px; text-align: center;
}
.spin-ic { color: var(--brand); animation: spin 1s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }

.queue-card { display: flex; flex-direction: column; gap: 14px; }
.thumbs { display: flex; flex-wrap: wrap; gap: 12px; }
.thumb { position: relative; width: 96px; height: 124px; border-radius: 14px; overflow: hidden; border: 1px solid var(--line); background: var(--surface-2); }
.thumb img { width: 100%; height: 100%; object-fit: cover; display: block; }
.pg-num { position: absolute; left: 6px; top: 6px; padding: 2px 7px; border-radius: 99px; background: rgba(0, 0, 0, 0.65); color: #fff; font-size: 0.72rem; font-weight: 700; }
.rm { position: absolute; right: 6px; top: 6px; width: 24px; height: 24px; border-radius: 50%; border: 0; background: rgba(0, 0, 0, 0.65); color: #fff; display: grid; place-items: center; cursor: pointer; }
.end { justify-content: flex-end; }

.hist-card { margin-top: 18px; }
.pad { padding: 16px 18px 6px; }
.nowrap { white-space: nowrap; }
.hist-table { table-layout: fixed; min-width: 520px; }
.hist-table .col-time { width: 28%; }
.hist-table .col-status { width: 28%; }
.hist-table .col-num { width: 22%; }
.hist-table.has-act .col-time { width: 26%; }
.hist-table.has-act .col-status { width: 24%; }
.hist-table.has-act .col-num { width: 15%; }
.hist-table.has-act .col-act { width: 20%; }
.hist-table th.c, .hist-table td.c { text-align: center; }
.hist-table th:first-child, .hist-table td:first-child { padding-left: 18px; }
.hist-table th:last-child, .hist-table td:last-child { padding-right: 18px; }
.err-note { display: block; margin-top: 4px; }

.review-bar { display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 12px 16px; margin-bottom: 14px; flex-wrap: wrap; }
.danger-text { color: var(--danger); }
.review-grid { display: grid; grid-template-columns: 360px minmax(0, 1fr); gap: 16px; align-items: start; }
.review-grid.no-img { grid-template-columns: 1fr; }
.img-panel { position: sticky; top: 18px; display: flex; flex-direction: column; gap: 12px; }
.page-tabs { display: flex; flex-wrap: wrap; gap: 6px; }
.img-box { border-radius: 14px; overflow: hidden; border: 1px solid var(--line); background: var(--surface-2); min-height: 240px; display: grid; place-items: center; }
.img-box img { width: 100%; max-height: 520px; object-fit: contain; display: block; cursor: zoom-in; }
.img-empty { padding: 40px; color: var(--muted); }
.zoom-img { width: 100%; max-height: 75vh; object-fit: contain; display: block; border-radius: 12px; }

.empty-rows { display: flex; flex-direction: column; align-items: center; gap: 10px; padding: 32px; color: var(--muted); }
.draft-row { display: flex; flex-direction: column; gap: 12px; }
.draft-row.off { opacity: 0.55; }
.draft-row.warn { border-color: var(--accent-100); }
.dr-top { display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; }
.dr-badges { display: flex; gap: 6px; flex-wrap: wrap; }
.raw-line { font-family: ui-monospace, monospace; font-size: 0.78rem; color: var(--muted); background: var(--surface-2); padding: 6px 10px; border-radius: 8px; }
.dr-fields { display: grid; grid-template-columns: 1.4fr 1fr; gap: 10px; }
.new-menu-box { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; padding: 10px 12px; border-radius: 12px; background: var(--brand-50); border: 1px solid var(--brand-100); }
.dr-nums { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 10px; align-items: end; }
.confirm-bar { position: sticky; bottom: 12px; display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap; border-color: var(--brand-100); }
.dup-opt { display: flex; align-items: center; gap: 12px; font-size: 0.86rem; flex-wrap: wrap; }
.radio { display: inline-flex; align-items: center; gap: 5px; font-weight: 600; cursor: pointer; }
.filter-pills { gap: 6px; flex-wrap: wrap; }
.pill-btn { border: 1px solid var(--line); background: var(--surface); color: var(--ink-2); border-radius: 99px; padding: 5px 11px; font-size: 0.78rem; font-weight: 650; cursor: pointer; }
.pill-btn.on { background: var(--brand); border-color: var(--brand); color: #fff; }

@media (max-width: 1024px) {
  .review-grid { grid-template-columns: 1fr; }
  .img-panel { position: static; }
}
@media (max-width: 640px) {
  .dr-fields, .new-menu-box, .dr-nums { grid-template-columns: 1fr; }
}
</style>
