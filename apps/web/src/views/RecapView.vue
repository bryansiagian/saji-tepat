<script setup lang="ts">
import { computed, nextTick, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { ChevronLeft, ChevronRight, Save, UtensilsCrossed, Check, AlertTriangle, Leaf, CalendarDays, SlidersHorizontal } from 'lucide-vue-next'
import StepperField from '../components/StepperField.vue'
import TriState from '../components/TriState.vue'
import EmptyState from '../components/EmptyState.vue'
import HelpTip from '../components/HelpTip.vue'
import FilterToolbar from '../components/FilterToolbar.vue'
import MenuAvatar from '../components/MenuAvatar.vue'
import { api, ApiError, errMsg } from '../api/client'
import type { DailyRecord, RecommendationList, RecordInput } from '../api/types'
import { useAuth } from '../stores/auth'
import { addDays, dayLong, SOURCE_LABEL } from '../lib/format'
import { isBlank, validateRecord } from '../lib/validate'
import { toast } from '../lib/toast'

const auth = useAuth()
const route = useRoute()
const qDate = typeof route.query.date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(route.query.date) && route.query.date <= auth.today ? route.query.date : null
const date = ref(qDate ?? auth.today)
const rows = ref<(RecordInput & { menu_name: string; category_id: string | null; source?: string; plan: number | null })[]>([])
const q = ref('')
const cat = ref('')
const statusFilter = ref<'all' | 'empty' | 'saved' | 'closed'>('all')
const errors = ref<Record<string, Record<string, string>>>({})
const loading = ref(true)
const saving = ref(false)
const dirty = ref(false)

async function load() {
  loading.value = true
  errors.value = {}
  try {
    const [rec, plan] = await Promise.all([
      api.get<{ records: DailyRecord[] }>(`/api/v1/daily-records?from=${date.value}&to=${date.value}`),
      api.get<RecommendationList>(`/api/v1/recommendations?date=${date.value}`).catch(() => null),
    ])
    const byMenu = new Map(rec.records.map((r) => [r.menu_id, r]))
    const planBy = new Map((plan?.items || []).map((i) => [i.menu_id, i.final_quantity ?? i.recommended]))
    const menus = auth.menus.filter((m) => m.active || byMenu.has(m.id))
    rows.value = menus.map((m) => {
      const r = byMenu.get(m.id)
      return {
        menu_id: m.id, menu_name: m.name, category_id: m.category_id ?? null, business_date: date.value,
        produced: r?.produced ?? null, sold: r?.sold ?? null, wasted: r?.wasted ?? null, stockout: r?.stockout ?? null,
        is_closed: r?.is_closed ?? false, note: r?.note ?? null, source: r?.source, plan: planBy.get(m.id) ?? null,
      }
    })
    await nextTick()
    dirty.value = false
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    loading.value = false
  }
}
onMounted(async () => {
  if (!auth.menus.length) await auth.loadMenus()
  load()
})
watch(date, load)
watch(rows, () => (dirty.value = true), { deep: true })

function unsold(r: RecordInput) {
  return r.produced !== null && r.sold !== null ? Math.max(r.produced - r.sold, 0) : null
}
function remaining(r: RecordInput) {
  const u = unsold(r)
  return u !== null && r.wasted !== null ? u - r.wasted : null
}

const hasUncategorized = computed(() => rows.value.some((r) => r.category_id === null))
const shownRows = computed(() => {
  const t = q.value.trim().toLowerCase()
  return rows.value.filter((r) => {
    if (cat.value && (cat.value === 'none' ? r.category_id !== null : r.category_id !== cat.value)) return false
    if (t && !r.menu_name.toLowerCase().includes(t)) return false
    if (statusFilter.value === 'empty' && (!isBlank(r) || r.is_closed)) return false
    if (statusFilter.value === 'saved' && !r.source) return false
    if (statusFilter.value === 'closed' && !r.is_closed) return false
    return true
  })
})
watch(() => auth.categories, (cs) => { if (cat.value && cat.value !== 'none' && !cs.some((c) => c.id === cat.value)) cat.value = '' })
const filled = computed(() => rows.value.filter((r) => !isBlank(r)))
const progress = computed(() => (rows.value.length ? Math.round((filled.value.length / rows.value.length) * 100) : 0))

/** Status kartu: periksa (error) / tersimpan / terisi (belum disimpan) / belum diisi. */
function status(r: (typeof rows.value)[number]) {
  if (errors.value[r.menu_id]) return { cls: 'red', text: 'Periksa', icon: AlertTriangle }
  if (r.is_closed) return { cls: '', text: 'Tidak dijual', icon: null }
  if (isBlank(r)) return { cls: 'amber', text: 'Belum diisi', icon: null }
  if (r.source) return { cls: 'green', text: 'Tersimpan', icon: Check }
  return { cls: 'blue', text: 'Terisi', icon: Check }
}

/** Kalimat ringkas di bawah input. */
function summaryLine(r: RecordInput) {
  const u = unsold(r)
  if (u === null) return null
  if (u === 0) return r.stockout ? 'Semua terjual dan stok habis — rekomendasi berikutnya akan memperhitungkannya.' : 'Semua porsi terjual.'
  const rem = remaining(r)
  if (rem === null) return `Tidak terjual ${u} porsi. Isi “terbuang” agar sisa layak bisa dihitung.`
  return `Tidak terjual ${u} porsi · ${Math.max(rem, 0)} masih layak, ${r.wasted} terbuang.`
}

async function save() {
  const errs: Record<string, Record<string, string>> = {}
  for (const r of filled.value) {
    const e = validateRecord(r, auth.today)
    if (Object.keys(e).length) errs[r.menu_id] = e
  }
  errors.value = errs
  if (Object.keys(errs).length) {
    toast('Periksa kembali isian yang ditandai merah.', 'error')
    return
  }
  if (!filled.value.length) {
    toast('Belum ada angka yang diisi.', 'info')
    return
  }
  saving.value = true
  try {
    const payload = filled.value.map(({ menu_id, business_date, produced, sold, wasted, stockout, is_closed, note }) => ({ menu_id, business_date, produced, sold, wasted, stockout, is_closed, note }))
    const res = await api.put<{ created: number; updated: number }>('/api/v1/daily-records', { records: payload })
    toast(`Rekap tersimpan: ${res.created} baru, ${res.updated} diperbarui.`)
    await load()
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) {
      const errs2: Record<string, Record<string, string>> = {}
      for (const [k, v] of Object.entries(e.fields)) {
        const m = /records\[(\d+)\]\.(\w+)/.exec(k)
        if (m) {
          const id = filled.value[Number(m[1])]?.menu_id
          if (id) (errs2[id] ||= {})[m[2]] = v
        }
      }
      errors.value = errs2
    }
    toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div class="title-help">
        <h1>Rekap Harian</h1>
        <HelpTip
          title="Panduan Rekap Harian"
          :items="[
            { label: 'Isi menu yang dijual saja', text: 'Menu yang dibiarkan kosong tidak dihitung dan tidak disimpan.' },
            { label: 'Kosong ≠ 0', text: 'Kosongkan angka yang tidak diketahui agar sistem tidak menganggap penjualanmu nol.' },
            { label: 'Terbuang', text: 'Hanya porsi yang benar-benar dibuang. Sisa yang masih layak (dibawa pulang, dijual besok, dibagikan) bukan terbuang.' },
            { label: 'Stok habis', text: 'Pilih Ya jika menu habis di hari itu.' },
          ]"
        />
      </div>
      <button class="btn btn-primary" :disabled="saving || loading" @click="save"><Save :size="17" /> {{ saving ? 'Menyimpan…' : 'Simpan rekap' }}</button>
    </div>

    <div class="top-grid">
      <div class="datebar card">
        <button class="btn btn-ghost btn-icon" aria-label="Hari sebelumnya" @click="date = addDays(date, -1)"><ChevronLeft :size="18" /></button>
        <div class="dl"><CalendarDays :size="18" /><b>{{ dayLong(date) }}</b></div>
        <button class="btn btn-ghost btn-icon" aria-label="Hari berikutnya" :disabled="date >= auth.today" @click="date = addDays(date, 1)"><ChevronRight :size="18" /></button>
        <input v-model="date" type="date" class="input sm" :max="auth.today" style="width: 160px; margin-left: auto" aria-label="Pilih tanggal" />
      </div>
      <div class="progress card">
        <div class="pg-top"><b>{{ filled.length }} menu diisi</b><span>dari {{ rows.length }} menu</span></div>
        <div class="pg-track"><div class="pg-bar" :style="{ width: progress + '%' }" /></div>
      </div>
    </div>

    <div v-if="loading" class="stack"><div v-for="i in 3" :key="i" class="skeleton" style="height: 160px" /></div>
    <EmptyState v-else-if="!rows.length" class="card" :icon="UtensilsCrossed" title="Belum ada menu" text="Tambahkan menu terlebih dahulu.">
      <RouterLink to="/menu" class="btn btn-primary">Kelola menu</RouterLink>
    </EmptyState>
    <template v-else>
      <FilterToolbar v-model:q="q" v-model:category="cat" :categories="auth.categories" :has-uncategorized="hasUncategorized" show-category>
        <template #right>
          <div class="ftb-box card">
            <SlidersHorizontal :size="16" />
            <select v-model="statusFilter" class="ftb-sel" aria-label="Filter status">
              <option value="all">Semua status</option>
              <option value="empty">Belum diisi</option>
              <option value="saved">Tersimpan</option>
              <option value="closed">Tidak dijual</option>
            </select>
          </div>
        </template>
      </FilterToolbar>
      <p v-if="!shownRows.length" class="muted none">Tidak ada menu yang cocok dengan filter ini.</p>
      <div v-else class="grid grid-2">
        <article v-for="(r, i) in shownRows" :key="r.menu_id" class="rr card" :class="{ closed: r.is_closed, err: errors[r.menu_id] }">
          <header>
            <MenuAvatar :menu-id="r.menu_id" :name="r.menu_name" :tone="i % 2 ? 'g' : 'o'" :size="40" :radius="12" />
          <div class="hd">
            <h3>{{ r.menu_name }}</h3>
            <small>
              <template v-if="r.plan !== null">Rencana {{ r.plan }} porsi</template>
              <template v-else>Belum ada rencana</template>
              <template v-if="r.source"> · {{ SOURCE_LABEL[r.source] }}</template>
            </small>
          </div>
          <span class="badge" :class="status(r).cls"><component :is="status(r).icon" v-if="status(r).icon" :size="12" /> {{ status(r).text }}</span>
        </header>

        <div class="inputs">
          <StepperField v-model="r.produced" label="Diproduksi" color="var(--c-produced)" :disabled="r.is_closed" :invalid="!!errors[r.menu_id]?.produced" />
          <StepperField v-model="r.sold" label="Terjual" color="var(--c-sold)" :disabled="r.is_closed" :invalid="!!errors[r.menu_id]?.sold" />
          <StepperField v-model="r.wasted" label="Terbuang" color="var(--c-wasted)" :disabled="r.is_closed" :invalid="!!errors[r.menu_id]?.wasted" />
        </div>
        <button v-if="r.produced === null && r.plan !== null && !r.is_closed" type="button" class="use-plan" @click="r.produced = r.plan">
          Isi “diproduksi” dari rencana ({{ r.plan }} porsi)
        </button>

        <div v-if="errors[r.menu_id]" class="err-line"><AlertTriangle :size="15" /> {{ Object.values(errors[r.menu_id]).join(' ') }}</div>

        <div class="so" :class="{ on: r.stockout === true }">
          <div>
            <b class="label-help">Stok habis di hari itu?
              <HelpTip
                size="sm"
                title="Tentang Stok Habis"
                :items="[
                  { label: 'Ya', text: 'Menu habis terjual di hari itu, sehingga permintaan sebenarnya mungkin lebih tinggi dari jumlah terjual.' },
                  { label: 'Tidak', text: 'Masih ada sisa di hari itu.' },
                ]"
              />
            </b>
            <small>{{ r.stockout === true ? 'Ya' : r.stockout === false ? 'Tidak' : 'Belum dipilih' }}</small>
          </div>
          <TriState v-model="r.stockout" small :disabled="r.is_closed" />
        </div>

        <div v-if="!errors[r.menu_id] && summaryLine(r)" class="sum-line"><Leaf :size="15" /> {{ summaryLine(r) }}</div>

        <div class="foot">
          <input v-model="r.note" class="input sm note" placeholder="Catatan (opsional)" maxlength="500" />
          <label class="check"><input v-model="r.is_closed" type="checkbox" /> Tidak dijual hari ini</label>
        </div>
      </article>
      </div>
    </template>

    <div v-if="rows.length" class="bottom-bar">
      <span v-if="dirty" class="muted small">Ada perubahan yang belum disimpan</span>
      <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="17" /> Simpan rekap ({{ filled.length }} menu)</button>
    </div>
  </div>
</template>

<style scoped>
.top-grid { display: grid; grid-template-columns: 1fr 340px; gap: 14px; margin-bottom: 14px; }
.datebar { display: flex; align-items: center; gap: 10px; padding: 10px 14px; flex-wrap: wrap; }
.dl { display: inline-flex; align-items: center; gap: 8px; color: var(--brand); }
.dl b { color: var(--ink); font-size: 1.02rem; }
.progress { padding: 14px 18px; background: var(--brand-50); border-color: var(--brand-100); box-shadow: none; display: flex; flex-direction: column; justify-content: center; gap: 10px; }
.pg-top { display: flex; justify-content: space-between; font-size: 0.88rem; color: var(--brand-700); }
.pg-top span { font-weight: 800; color: var(--brand); }
.pg-track { height: 8px; border-radius: 99px; background: var(--brand-100); overflow: hidden; }
.pg-bar { height: 100%; background: var(--brand); border-radius: 99px; transition: width 0.3s; }
.legend { margin-bottom: 16px; }
.rr { padding: 18px; display: flex; flex-direction: column; gap: 14px; }
.rr.closed { background: var(--surface-2); }
.rr.err { border-color: var(--danger); box-shadow: 0 0 0 1px var(--danger); }
.none { margin: 0 0 14px; }
.rr header { display: flex; gap: 12px; align-items: center; }
.hd { flex: 1; min-width: 0; }
.hd h3 { font-size: 1rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.hd small { color: var(--muted); font-size: 0.78rem; }
.inputs { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 10px; }
.use-plan { align-self: flex-start; margin-top: -6px; border: 0; background: none; padding: 0; font: inherit; font-size: 0.8rem; font-weight: 700; color: var(--brand); cursor: pointer; }
.err-line { display: flex; gap: 8px; align-items: flex-start; font-size: 0.82rem; font-weight: 650; color: var(--danger); }
.err-line svg { flex: none; margin-top: 2px; }
.so { display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 10px 12px; border-radius: 12px; background: var(--surface-2); flex-wrap: wrap; }
.so.on { background: var(--stockout-50); }
.so > div:first-child { display: flex; flex-direction: column; }
.so b { font-size: 0.86rem; }
.so small { font-size: 0.76rem; color: var(--muted); }
.so.on small { color: var(--c-stockout); }
.sum-line { display: flex; gap: 8px; align-items: flex-start; font-size: 0.8rem; color: var(--ink-2); }
.sum-line svg { color: var(--brand); flex: none; margin-top: 1px; }
.foot { display: flex; gap: 12px; align-items: center; justify-content: space-between; flex-wrap: wrap; padding-top: 12px; border-top: 1px solid var(--line-2); }
.note { flex: 1; min-width: 200px; }
.bottom-bar { display: flex; align-items: center; justify-content: flex-end; gap: 14px; margin-top: 18px; flex-wrap: wrap; }
@media (max-width: 1100px) { .top-grid { grid-template-columns: 1fr; } }
@media (max-width: 520px) { .inputs { grid-template-columns: 1fr; } }
</style>
