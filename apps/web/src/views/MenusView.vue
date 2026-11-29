<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { Plus, Pencil, Trash2, X, Tag, UtensilsCrossed, Save, Power, Wallet, Gauge, Info, Search, Layers, ArrowUp, ArrowDown, Check } from 'lucide-vue-next'
import Modal from '../components/Modal.vue'
import NumField from '../components/NumField.vue'
import MoneyField from '../components/MoneyField.vue'
import EmptyState from '../components/EmptyState.vue'
import CategoryFilter from '../components/CategoryFilter.vue'
import PhotoPicker from '../components/PhotoPicker.vue'
import { api, ApiError, errMsg, mediaUrl, photoForm } from '../api/client'
import type { Category, Menu } from '../api/types'
import { useAuth } from '../stores/auth'
import { idr } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
onMounted(() => auth.loadMenus())

const form = reactive({ id: '', name: '', category: '', price: null as number | null, cost: null as number | null, capacity: null as number | null, active: true })
const formOpen = ref(false)
const fields = ref<Record<string, string>>({})
const saving = ref(false)
const aliasInput = reactive<Record<string, string>>({})
const toDelete = ref<Menu | null>(null)

const initials = (name: string) => name.split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
/** Margin kotor per porsi (harga − biaya bahan), hanya bila keduanya diisi. */
function margin(m: Menu) {
  if (m.price_idr === null || m.cost_per_portion_idr === null || m.price_idr <= 0) return null
  const v = m.price_idr - m.cost_per_portion_idr
  return { value: v, pct: (v / m.price_idr) * 100, costPct: Math.min(100, (m.cost_per_portion_idr / m.price_idr) * 100) }
}
const q = ref('')
const cat = ref('')
/** Cari berdasarkan nama menu atau alias di buku catatan, lalu saring per kategori. */
const shownMenus = computed(() => {
  const t = q.value.trim().toLowerCase()
  return auth.menus.filter((m) =>
    (!cat.value || (cat.value === 'none' ? m.category_id === null : m.category_id === cat.value)) &&
    (!t || m.name.toLowerCase().includes(t) || m.aliases.some((a) => a.alias.toLowerCase().includes(t))))
})
const activeCount = computed(() => auth.menus.filter((m) => m.active).length)
const avgMargin = computed(() => {
  const ms = auth.menus.filter((m) => m.active).map(margin).filter((x): x is NonNullable<ReturnType<typeof margin>> => x !== null)
  return ms.length ? ms.reduce((a, x) => a + x.pct, 0) / ms.length : null
})
const missingCost = computed(() => auth.menus.filter((m) => m.active && m.cost_per_portion_idr === null).length)

// ---------- Foto menu ----------
const photoUrl = ref<string | null>(null) // foto tersimpan di server
const pendingPhoto = ref<File | null>(null) // menu baru: diunggah setelah Simpan
const pendingPreview = ref<string | null>(null)
const photoBusy = ref(false)
const photoShown = computed(() => pendingPreview.value ?? photoUrl.value)
function resetPhoto(url: string | null) {
  if (pendingPreview.value) URL.revokeObjectURL(pendingPreview.value)
  photoUrl.value = url
  pendingPhoto.value = null
  pendingPreview.value = null
}
async function pickMenuPhoto(file: File) {
  if (!form.id) {
    resetPhoto(null)
    pendingPhoto.value = file
    pendingPreview.value = URL.createObjectURL(file)
    return
  }
  photoBusy.value = true
  try {
    const m = await api.uploadPut<Menu>(`/api/v1/menus/${form.id}/photo`, photoForm(file))
    photoUrl.value = m.photo_url ?? null
    await auth.loadMenus()
    toast('Foto menu diperbarui.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    photoBusy.value = false
  }
}
async function removeMenuPhoto() {
  if (!form.id) return resetPhoto(null)
  photoBusy.value = true
  try {
    await api.del(`/api/v1/menus/${form.id}/photo`)
    photoUrl.value = null
    await auth.loadMenus()
    toast('Foto menu dihapus.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    photoBusy.value = false
  }
}

function openNew() {
  Object.assign(form, { id: '', name: '', category: cat.value && cat.value !== 'none' ? cat.value : '', price: null, cost: null, capacity: null, active: true })
  resetPhoto(null)
  fields.value = {}
  formOpen.value = true
}
function openEdit(m: Menu) {
  Object.assign(form, { id: m.id, name: m.name, category: m.category_id ?? '', price: m.price_idr, cost: m.cost_per_portion_idr, capacity: m.capacity, active: m.active })
  resetPhoto(m.photo_url ?? null)
  fields.value = {}
  formOpen.value = true
}

async function save() {
  saving.value = true
  fields.value = {}
  try {
    const body = {
      name: form.name, category_id: form.category || null, clear_category: !form.category, price_idr: form.price, cost_per_portion_idr: form.cost, capacity: form.capacity, active: form.active,
      clear_price: form.price === null, clear_cost: form.cost === null, clear_capacity: form.capacity === null,
    }
    if (form.id) await api.patch(`/api/v1/menus/${form.id}`, body)
    else {
      const created = await api.post<Menu>('/api/v1/menus', body)
      // Menu baru: foto yang dipilih diunggah setelah menu tersimpan.
      if (pendingPhoto.value) {
        try {
          await api.uploadPut(`/api/v1/menus/${created.id}/photo`, photoForm(pendingPhoto.value))
        } catch (e) {
          toast(`Menu tersimpan, tapi foto gagal diunggah: ${errMsg(e)}`, 'error')
        }
      }
    }
    await auth.loadMenus()
    toast(form.id ? 'Menu diperbarui.' : 'Menu ditambahkan.')
    formOpen.value = false
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) fields.value = e.fields
    else toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}

async function toggle(m: Menu) {
  try {
    await api.patch(`/api/v1/menus/${m.id}`, { active: !m.active })
    await auth.loadMenus()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}

async function remove() {
  if (!toDelete.value) return
  try {
    const r = await api.del<{ result: string }>(`/api/v1/menus/${toDelete.value.id}`)
    toast(r.result === 'deactivated' ? 'Menu dinonaktifkan (riwayatnya tetap disimpan).' : 'Menu dihapus.')
    toDelete.value = null
    await auth.loadMenus()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}

async function addAlias(m: Menu) {
  const v = (aliasInput[m.id] || '').trim()
  if (!v) return
  try {
    await api.post(`/api/v1/menus/${m.id}/aliases`, { alias: v })
    aliasInput[m.id] = ''
    await auth.loadMenus()
  } catch (e) {
    toast(e instanceof ApiError && e.fields.alias ? e.fields.alias : errMsg(e), 'error')
  }
}
/* ---- Kelola kategori ---- */
const catOpen = ref(false)
const newCat = ref('')
const catErr = ref('')
const editing = ref('')
const editName = ref('')
const catToDelete = ref<Category | null>(null)

function catError(e: unknown) {
  return e instanceof ApiError && e.fields.name ? e.fields.name : errMsg(e)
}
async function addCategory() {
  const name = newCat.value.trim()
  if (!name) return
  catErr.value = ''
  try {
    await api.post('/api/v1/menu-categories', { name })
    newCat.value = ''
    await auth.loadMenus()
  } catch (e) {
    catErr.value = catError(e)
  }
}
function startRename(c: Category) {
  editing.value = c.id
  editName.value = c.name
  catErr.value = ''
}
async function rename(c: Category) {
  const name = editName.value.trim()
  if (!name || name === c.name) { editing.value = ''; return }
  try {
    await api.patch(`/api/v1/menu-categories/${c.id}`, { name })
    editing.value = ''
    await auth.loadMenus()
  } catch (e) {
    catErr.value = catError(e)
  }
}
async function move(i: number, dir: -1 | 1) {
  const ids = auth.categories.map((c) => c.id)
  const j = i + dir
  if (j < 0 || j >= ids.length) return
  ;[ids[i], ids[j]] = [ids[j], ids[i]]
  try {
    await api.put('/api/v1/menu-categories/order', { ids })
    await auth.loadMenus()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
async function removeCategory() {
  if (!catToDelete.value) return
  try {
    await api.del(`/api/v1/menu-categories/${catToDelete.value.id}`)
    if (cat.value === catToDelete.value.id) cat.value = ''
    toast('Kategori dihapus. Menu di dalamnya tetap ada tanpa kategori.')
    catToDelete.value = null
    await auth.loadMenus()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
function closeCats() {
  catOpen.value = false
  editing.value = ''
  catErr.value = ''
}

async function removeAlias(id: string) {
  try {
    await api.del(`/api/v1/menu-aliases/${id}`)
    await auth.loadMenus()
  } catch (e) {
    toast(errMsg(e), 'error')
  }
}
</script>

<template>
  <div class="page">
    <div class="page-head">
      <div>
        <h1>Menu</h1>
        <p>Satuan dihitung per porsi. Biaya bahan dipakai untuk memperkirakan kerugian dari makanan terbuang.</p>
      </div>
      <div class="row head-actions">
        <button class="btn btn-ghost" @click="catOpen = true"><Layers :size="17" /> Kelola kategori</button>
        <button class="btn btn-primary" @click="openNew"><Plus :size="17" /> Tambah menu</button>
      </div>
    </div>

    <EmptyState v-if="!auth.menus.length" class="card" :icon="UtensilsCrossed" title="Belum ada menu" text="Tambahkan menu yang Anda jual setiap hari.">
      <button class="btn btn-primary" @click="openNew"><Plus :size="17" /> Tambah menu</button>
    </EmptyState>

    <template v-else>
      <div class="summary">
        <div class="sum card"><span class="icon-box" style="background: var(--brand-50); color: var(--brand)"><UtensilsCrossed :size="18" /></span><div><small>Menu aktif</small><b class="num">{{ activeCount }}<em> / {{ auth.menus.length }}</em></b></div></div>
        <div class="sum card"><span class="icon-box" style="background: var(--accent-50); color: var(--accent-700)"><Wallet :size="18" /></span><div><small>Rata-rata margin bahan</small><b class="num">{{ avgMargin === null ? '—' : Math.round(avgMargin) + '%' }}</b></div></div>
        <div class="sum card tip" :class="{ ok: !missingCost }">
          <Info :size="16" />
          <span v-if="missingCost">{{ missingCost }} menu belum punya biaya bahan — isi agar nilai makanan terbuang bisa dihitung.</span>
          <span v-else>Semua menu aktif punya biaya bahan, nilai makanan terbuang bisa dihitung.</span>
        </div>
      </div>

      <div class="search card">
        <Search :size="18" />
        <input v-model="q" class="search-in" placeholder="Cari" aria-label="Cari menu" />
        <button v-if="q" class="clear" aria-label="Hapus pencarian" @click="q = ''"><X :size="16" /></button>
      </div>
      <CategoryFilter v-model="cat" :categories="auth.categories" :items="auth.menus" />
      <p v-if="q && !shownMenus.length" class="muted none">Tidak ada menu yang cocok dengan “{{ q }}”.</p>
      <p v-else-if="cat && !shownMenus.length" class="muted none">Belum ada menu di kategori ini.</p>

      <div class="grid grid-3">
        <article v-for="(m, i) in shownMenus" :key="m.id" class="menu card" :class="{ off: !m.active }">
          <header>
            <div class="mi" :class="i % 2 ? 'g' : 'o'"><img v-if="m.photo_url" :src="mediaUrl(m.photo_url) ?? ''" :alt="`Foto ${m.name}`" loading="lazy" /><template v-else>{{ initials(m.name) }}</template></div>
            <div class="mt">
              <h3>{{ m.name }}</h3>
              <div class="meta">
                <span v-if="m.category_name" class="badge cat-badge">{{ m.category_name }}</span>
                <span v-if="!m.active" class="badge">Nonaktif</span>
                <span class="muted small">{{ m.record_count }} rekap</span>
              </div>
            </div>
            <button class="btn btn-ghost btn-icon btn-sm" aria-label="Ubah" @click="openEdit(m)"><Pencil :size="15" /></button>
          </header>

          <div class="price">
            <div><small>Harga jual</small><b class="num">{{ idr(m.price_idr) }}</b></div>
            <div class="r"><small>Biaya bahan</small><span class="num">{{ idr(m.cost_per_portion_idr) }}</span></div>
          </div>
          <div v-if="margin(m)" class="mbar">
            <div class="mtrack"><div class="mcost" :style="{ width: margin(m)!.costPct + '%' }" /></div>
            <div class="mlabel"><span><i class="c" />Bahan</span><span class="mv">Margin {{ idr(margin(m)!.value) }} · {{ Math.round(margin(m)!.pct) }}%</span></div>
          </div>
          <p v-else class="muted small nomargin">Isi harga & biaya bahan untuk melihat margin.</p>

          <div class="cap"><Gauge :size="15" /> Kapasitas <b class="num">{{ m.capacity === null ? 'tidak dibatasi' : m.capacity + ' porsi/hari' }}</b></div>

          <div class="aliases">
            <span class="label"><Tag :size="13" /> Alias di buku catatan</span>
            <div class="chips">
              <span v-for="a in m.aliases" :key="a.id" class="chip">{{ a.alias }}<button :aria-label="`Hapus alias ${a.alias}`" @click="removeAlias(a.id)"><X :size="12" /></button></span>
              <form class="alias-add" @submit.prevent="addAlias(m)">
                <input v-model="aliasInput[m.id]" class="input sm" placeholder="+ alias" maxlength="40" />
              </form>
            </div>
          </div>
          <footer>
            <button class="btn btn-ghost btn-sm" @click="toggle(m)"><Power :size="14" /> {{ m.active ? 'Nonaktifkan' : 'Aktifkan' }}</button>
            <button class="btn btn-ghost btn-sm danger-text" @click="toDelete = m"><Trash2 :size="14" /> Hapus</button>
          </footer>
        </article>
        <button v-if="!q" class="menu add card" type="button" @click="openNew">
          <span class="icon-box"><Plus :size="20" /></span>
          <b>Tambah menu</b>
          <small>Nama, harga, dan biaya bahan per porsi</small>
        </button>
      </div>
    </template>

    <Modal v-if="formOpen" :title="form.id ? 'Ubah menu' : 'Tambah menu'" @close="formOpen = false">
      <form class="stack" @submit.prevent="save">
        <div class="field">
          <span class="label">Foto makanan <small class="muted">(opsional)</small></span>
          <PhotoPicker :url="photoShown" :size="88" :radius="20" :busy="photoBusy" label="Foto menu" @pick="pickMenuPhoto" @remove="removeMenuPhoto" />
        </div>
        <div class="field">
          <label for="mn">Nama menu</label>
          <input id="mn" v-model="form.name" class="input" :class="{ invalid: fields.name }" maxlength="80" required />
          <span v-if="fields.name" class="err">{{ fields.name }}</span>
        </div>
        <div class="field">
          <label for="mc">Kategori</label>
          <select id="mc" v-model="form.category" class="input" :class="{ invalid: fields.category_id }">
            <option value="">Tanpa kategori</option>
            <option v-for="c in auth.categories" :key="c.id" :value="c.id">{{ c.name }}</option>
          </select>
          <span v-if="fields.category_id" class="err">{{ fields.category_id }}</span>
          <span v-else-if="!auth.categories.length" class="hint">Belum ada kategori. Buat lewat tombol “Kelola kategori”.</span>
        </div>
        <div class="grid grid-2">
          <div class="field"><label>Harga jual</label><MoneyField v-model="form.price" placeholder="opsional" :invalid="!!fields.price_idr" /></div>
          <div class="field"><label>Biaya bahan/porsi</label><MoneyField v-model="form.cost" placeholder="opsional" :invalid="!!fields.cost_per_portion_idr" /></div>
        </div>
        <div class="field">
          <label>Kapasitas produksi per hari (porsi)</label>
          <NumField v-model="form.capacity" placeholder="opsional" :invalid="!!fields.capacity" />
          <span class="hint">Rekomendasi tidak akan melebihi kapasitas ini.</span>
        </div>
        <label class="check"><input v-model="form.active" type="checkbox" /> Menu aktif (muncul di rencana & rekap)</label>
      </form>
      <template #footer>
        <button class="btn btn-ghost" @click="formOpen = false">Batal</button>
        <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="16" /> Simpan</button>
      </template>
    </Modal>

    <Modal v-if="catOpen && !catToDelete" title="Kelola kategori" subtitle="Urutan di sini dipakai di daftar menu dan rencana produksi." @close="closeCats">
      <form class="cat-add" @submit.prevent="addCategory">
        <input v-model="newCat" class="input" placeholder="Nama kategori baru, mis. Minuman" maxlength="40" aria-label="Nama kategori baru" />
        <button class="btn btn-primary" type="submit" :disabled="!newCat.trim()"><Plus :size="16" /> Tambah</button>
      </form>
      <p v-if="catErr" class="err">{{ catErr }}</p>
      <p v-if="!auth.categories.length" class="muted small">Belum ada kategori.</p>
      <ul v-else class="cat-list">
        <li v-for="(c, i) in auth.categories" :key="c.id">
          <div class="ord">
            <button class="btn btn-ghost btn-icon btn-sm" :disabled="i === 0" :aria-label="`Naikkan ${c.name}`" @click="move(i, -1)"><ArrowUp :size="15" /></button>
            <button class="btn btn-ghost btn-icon btn-sm" :disabled="i === auth.categories.length - 1" :aria-label="`Turunkan ${c.name}`" @click="move(i, 1)"><ArrowDown :size="15" /></button>
          </div>
          <form v-if="editing === c.id" class="cat-edit" @submit.prevent="rename(c)">
            <input v-model="editName" class="input sm" maxlength="40" aria-label="Nama kategori" />
            <button class="btn btn-primary btn-icon btn-sm" type="submit" aria-label="Simpan nama"><Check :size="15" /></button>
            <button class="btn btn-ghost btn-icon btn-sm" type="button" aria-label="Batal" @click="editing = ''"><X :size="15" /></button>
          </form>
          <template v-else>
            <div class="cat-name"><b>{{ c.name }}</b><small class="muted">{{ c.menu_count }} menu</small></div>
            <button class="btn btn-ghost btn-icon btn-sm" :aria-label="`Ubah ${c.name}`" @click="startRename(c)"><Pencil :size="15" /></button>
            <button class="btn btn-ghost btn-icon btn-sm danger-text" :aria-label="`Hapus ${c.name}`" @click="catToDelete = c"><Trash2 :size="15" /></button>
          </template>
        </li>
      </ul>
      <template #footer>
        <button class="btn btn-primary" @click="closeCats">Selesai</button>
      </template>
    </Modal>

    <Modal v-if="catToDelete" :title="`Hapus kategori ${catToDelete.name}?`" @close="catToDelete = null">
      <p v-if="catToDelete.menu_count">{{ catToDelete.menu_count }} menu di kategori ini <b>tidak ikut terhapus</b>; menu tersebut menjadi tanpa kategori.</p>
      <p v-else>Kategori ini belum dipakai menu mana pun.</p>
      <template #footer>
        <button class="btn btn-ghost" @click="catToDelete = null">Batal</button>
        <button class="btn btn-danger" @click="removeCategory">Hapus</button>
      </template>
    </Modal>

    <Modal v-if="toDelete" :title="`Hapus ${toDelete.name}?`" @close="toDelete = null">
      <p v-if="toDelete.record_count">Menu ini punya <b>{{ toDelete.record_count }} rekap</b>. Agar riwayat tetap utuh, menu akan <b>dinonaktifkan</b>, bukan dihapus permanen.</p>
      <p v-else>Menu ini belum punya rekap dan akan dihapus permanen.</p>
      <template #footer>
        <button class="btn btn-ghost" @click="toDelete = null">Batal</button>
        <button class="btn btn-danger" @click="remove">{{ toDelete.record_count ? 'Nonaktifkan' : 'Hapus' }}</button>
      </template>
    </Modal>
  </div>
</template>

<style scoped>
.menu { display: flex; flex-direction: column; gap: 14px; }
.menu.off { opacity: 0.75; background: var(--surface-2); }
.menu header { display: flex; gap: 12px; align-items: flex-start; }
.mi { width: 44px; height: 44px; border-radius: 13px; font-weight: 800; font-size: 0.88rem; display: grid; place-items: center; flex: none; }
.mi { overflow: hidden; }
.mi img { width: 100%; height: 100%; object-fit: cover; display: block; }
.mi.o { background: var(--accent-50); color: var(--accent-700); }
.mi.g { background: var(--brand-50); color: var(--brand); }
.search { display: flex; align-items: center; gap: 10px; padding: 0 16px; height: 50px; margin-bottom: 16px; color: var(--muted); }
.search:focus-within { border-color: var(--brand); box-shadow: var(--focus); }
.search-in { flex: 1; border: 0; outline: none; background: transparent; font: inherit; font-size: 0.95rem; color: var(--ink); }
.clear { border: 0; background: var(--surface-2); border-radius: 50%; width: 28px; height: 28px; display: grid; place-items: center; cursor: pointer; color: var(--muted); }
.none { margin: 0 0 16px; }
.summary { display: grid; grid-template-columns: 220px 240px 1fr; gap: 14px; margin-bottom: 16px; }
.sum { display: flex; align-items: center; gap: 12px; padding: 14px 16px; }
.sum div { display: flex; flex-direction: column; }
.sum small { font-size: 0.76rem; color: var(--muted); font-weight: 600; }
.sum b { font-size: 1.35rem; font-weight: 800; letter-spacing: -0.02em; }
.sum em { font-style: normal; font-size: 0.85rem; color: var(--muted); }
.sum.tip { background: var(--warn-50); border-color: #efdcb4; color: #7a520f; font-size: 0.84rem; font-weight: 600; box-shadow: none; }
.sum.tip.ok { background: var(--brand-50); border-color: var(--brand-100); color: var(--brand-700); }
.sum.tip svg { flex: none; }
.price { display: flex; justify-content: space-between; align-items: flex-end; padding: 12px 14px; border-radius: 14px; background: var(--surface-2); }
.price div { display: flex; flex-direction: column; }
.price .r { text-align: right; }
.price small { font-size: 0.74rem; color: var(--muted); font-weight: 600; }
.price b { font-size: 1.3rem; font-weight: 800; letter-spacing: -0.02em; }
.price span { font-weight: 700; color: var(--ink-2); }
.mbar { display: flex; flex-direction: column; gap: 6px; }
.mtrack { height: 8px; border-radius: 99px; background: var(--brand-100); overflow: hidden; }
.mcost { height: 100%; background: var(--accent); border-radius: 99px; }
.mlabel { display: flex; justify-content: space-between; font-size: 0.76rem; color: var(--muted); }
.mlabel span { display: inline-flex; align-items: center; gap: 5px; }
.mlabel i { width: 8px; height: 8px; border-radius: 50%; background: var(--accent); }
.mv { color: var(--brand) !important; font-weight: 750; }
.nomargin { margin-top: -4px; }
.cap { display: flex; align-items: center; gap: 6px; font-size: 0.84rem; color: var(--muted); }
.cap svg { color: var(--brand); }
.cap b { color: var(--ink); font-weight: 700; }
.menu.add { border: 1.5px dashed var(--line-strong); background: transparent; box-shadow: none; align-items: center; justify-content: center; text-align: center; cursor: pointer; font: inherit; color: var(--ink-2); min-height: 260px; gap: 8px; }
.menu.add:hover { border-color: var(--brand); color: var(--brand); }
.menu.add .icon-box { background: var(--brand-50); color: var(--brand); width: 44px; height: 44px; }
.menu.add small { color: var(--muted); }
@media (max-width: 1100px) { .summary { grid-template-columns: 1fr 1fr; } .sum.tip { grid-column: span 2; } }
.mt { flex: 1; min-width: 0; }
.mt h3 { margin-bottom: 4px; }
dl { margin: 0; display: grid; gap: 6px; }
dl div { display: flex; justify-content: space-between; font-size: 0.88rem; }
dt { color: var(--muted); }
dd { margin: 0; font-weight: 650; }
.aliases .label { display: flex; align-items: center; gap: 5px; margin-bottom: 6px; font-size: 0.8rem; }
.chips { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
.chip { display: inline-flex; align-items: center; gap: 4px; padding: 4px 4px 4px 10px; border-radius: 999px; background: var(--brand-50); color: var(--brand-700); font-size: 0.8rem; font-weight: 650; }
.chip button { border: 0; background: transparent; cursor: pointer; color: inherit; display: grid; place-items: center; padding: 2px; border-radius: 50%; }
.chip button:hover { background: rgba(0, 0, 0, 0.06); }
.alias-add .input { width: 90px; height: 30px; font-size: 0.8rem; border-style: dashed; border-radius: 99px; }
.menu footer { display: flex; justify-content: space-between; border-top: 1px solid var(--line-2); padding-top: 12px; margin-top: auto; }
.danger-text { color: var(--danger); }
.head-actions { gap: 10px; flex-wrap: wrap; }
.cat-badge { background: var(--accent-50); color: var(--accent-700); }
.meta { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; }
.cat-add { display: flex; gap: 8px; margin-bottom: 8px; }
.cat-add .input { flex: 1; }
.cat-list { list-style: none; margin: 12px 0 0; padding: 0; display: flex; flex-direction: column; gap: 6px; }
.cat-list li { display: flex; align-items: center; gap: 8px; padding: 6px 8px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
.ord { display: flex; gap: 2px; }
.cat-name { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.cat-name small { font-size: 0.76rem; }
.cat-edit { flex: 1; display: flex; gap: 6px; }
.cat-edit .input { flex: 1; }
</style>
