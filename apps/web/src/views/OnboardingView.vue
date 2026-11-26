<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Store, UtensilsCrossed, Database, FileSpreadsheet, Table2, BookOpenText, Sparkles, Plus, Trash2, ArrowRight, Check } from 'lucide-vue-next'
import Logo from '../components/Logo.vue'
import { useAuth } from '../stores/auth'
import { api, ApiError, errMsg } from '../api/client'
import { toast } from '../lib/toast'
import type { Menu } from '../api/types'

const auth = useAuth()
const router = useRouter()
const step = ref(auth.menus.length ? 3 : 1)
const storeName = ref(auth.store?.name || '')
const buffer = ref(auth.store?.buffer_percent ?? 0)
const drafts = reactive([{ name: '', price: '' }, { name: '', price: '' }])
const busy = ref(false)
const error = ref('')

const steps = [
  { n: 1, label: 'Usaha', icon: Store },
  { n: 2, label: 'Menu', icon: UtensilsCrossed },
  { n: 3, label: 'Data', icon: Database },
]

async function saveStore() {
  error.value = ''
  busy.value = true
  try {
    await auth.updateStore({ name: storeName.value, buffer_percent: buffer.value })
    step.value = 2
  } catch (e) {
    error.value = errMsg(e)
  } finally {
    busy.value = false
  }
}

async function saveMenus() {
  error.value = ''
  const list = drafts.filter((d) => d.name.trim())
  if (!list.length && !auth.menus.length) {
    error.value = 'Tambahkan minimal satu menu.'
    return
  }
  busy.value = true
  try {
    for (const d of list) {
      const price = d.price.replace(/\D/g, '')
      await api.post<Menu>('/api/v1/menus', { name: d.name, price_idr: price ? Number(price) : null })
    }
    await auth.loadMenus()
    drafts.splice(0, drafts.length, { name: '', price: '' })
    step.value = 3
  } catch (e) {
    error.value = e instanceof ApiError && e.fields.name ? `${e.fields.name}` : errMsg(e)
    await auth.loadMenus()
  } finally {
    busy.value = false
  }
}

async function finish(to: string) {
  busy.value = true
  try {
    await auth.updateStore({ onboarding_done: true })
    toast('Toko siap digunakan!')
    router.push(to)
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    busy.value = false
  }
}

const choices = [
  { icon: FileSpreadsheet, title: 'Saya punya CSV / Excel', text: 'Unggah file, cek pratinjau, lalu simpan.', to: '/impor', tone: 't-blue' },
  { icon: Table2, title: 'Isi manual', text: 'Isi tabel tanggal × terjual/diproduksi/terbuang.', to: '/riwayat?isi=1', tone: 't-green' },
  { icon: BookOpenText, title: 'Saya punya buku catatan', text: 'Foto halaman buku lewat aplikasi Android SajiTepat (Smart Ledger Scan).', to: '/riwayat?scan=1', tone: 't-orange' },
  { icon: Sparkles, title: 'Mulai tanpa histori', text: 'Rencanakan manual dulu; rekomendasi muncul setelah 7 hari data.', to: '/rencana', tone: 't-purple' },
]
</script>

<template>
  <div class="ob">
    <header class="ob-head"><Logo :size="38" /><span class="ob-step">Langkah {{ step }} dari 3</span></header>
    <div class="ob-body">
      <ol class="steps">
        <li v-for="s in steps" :key="s.n" :class="{ done: step > s.n, on: step === s.n }">
          <span class="bubble"><Check v-if="step > s.n" :size="15" /><component :is="s.icon" v-else :size="15" /></span>
          {{ s.label }}
        </li>
      </ol>

      <section v-if="step === 1" class="card panel">
        <h1>Kenalkan usaha Anda</h1>
        <p class="muted">Data setiap toko terpisah dan hanya bisa dilihat oleh pemiliknya.</p>
        <div class="stack form">
          <div class="field">
            <label for="sn">Nama usaha</label>
            <input id="sn" v-model="storeName" class="input" />
          </div>
          <div class="field">
            <label for="buf">Cadangan produksi (buffer)</label>
            <div class="row">
              <input id="buf" v-model.number="buffer" type="range" min="0" max="30" step="1" class="range" />
              <span class="badge green num">{{ buffer }}%</span>
            </div>
            <div class="example">Contoh: estimasi <b class="num">40</b> porsi → disarankan <b class="num">{{ Math.ceil(40 * (1 + buffer / 100)) }}</b> porsi</div>
            <span class="hint">Tambahan di atas estimasi untuk mengurangi risiko kehabisan. 0% = tanpa cadangan. Bisa diubah kapan saja.</span>
          </div>
          <div class="field">
            <label>Zona waktu</label>
            <input class="input" value="Asia/Jakarta (WIB)" disabled />
          </div>
          <div v-if="error" class="alert danger">{{ error }}</div>
          <button class="btn btn-primary" :disabled="busy || !storeName.trim()" @click="saveStore">Lanjut <ArrowRight :size="17" /></button>
        </div>
      </section>

      <section v-else-if="step === 2" class="card panel">
        <h1>Menu apa saja yang Anda jual?</h1>
        <p class="muted">Mulai dengan 1–3 menu utama. Satuan dihitung dalam <b>porsi</b>. Harga opsional.</p>
        <div v-if="auth.menus.length" class="existing">
          <span v-for="m in auth.menus" :key="m.id" class="badge green">{{ m.name }}</span>
        </div>
        <div class="stack form">
          <div v-for="(d, i) in drafts" :key="i" class="menu-row">
            <input v-model="d.name" class="input" :placeholder="['Mis. Nasi Goreng', 'Mis. Ayam Geprek', 'Mis. Es Teh'][i] || 'Nama menu'" />
            <input v-model="d.price" class="input price" inputmode="numeric" placeholder="Harga (Rp)" />
            <button v-if="drafts.length > 1" class="btn btn-ghost btn-icon" aria-label="Hapus baris" @click="drafts.splice(i, 1)"><Trash2 :size="16" /></button>
          </div>
          <button v-if="drafts.length < 6" class="btn btn-soft btn-sm add" @click="drafts.push({ name: '', price: '' })"><Plus :size="16" /> Tambah baris</button>
          <div v-if="error" class="alert danger">{{ error }}</div>
          <div class="row between">
            <button class="btn btn-ghost" @click="step = 1">Kembali</button>
            <button class="btn btn-primary" :disabled="busy" @click="saveMenus">{{ busy ? 'Menyimpan…' : 'Simpan menu' }} <ArrowRight :size="17" /></button>
          </div>
        </div>
      </section>

      <section v-else class="card panel">
        <h1>Bagaimana Anda ingin memasukkan data penjualan?</h1>
        <p class="muted">Pilih salah satu. Anda tetap bisa memakai cara lain nanti.</p>
        <div class="choices">
          <button v-for="c in choices" :key="c.title" class="choice" :disabled="busy" @click="finish(c.to)">
            <span class="ci" :class="c.tone"><component :is="c.icon" :size="22" /></span>
            <span><b>{{ c.title }}</b><small>{{ c.text }}</small></span>
            <ArrowRight :size="18" class="go" />
          </button>
        </div>
        <button class="btn btn-ghost btn-sm back" @click="step = 2">Kembali ke menu</button>
      </section>
    </div>
  </div>
</template>

<style scoped>
.ob { min-height: 100vh; background: radial-gradient(80% 60% at 100% 0%, #fdf0e8 0%, transparent 60%), var(--bg); }
.ob-head { padding: 20px 28px; display: flex; align-items: center; justify-content: space-between; }
.ob-step { font-size: 0.82rem; font-weight: 700; color: var(--muted); }
.example { padding: 10px 12px; border-radius: 12px; background: var(--accent-50); color: var(--accent-700); font-size: 0.84rem; }
.example b { color: var(--ink); }
.ob-body { max-width: 640px; margin: 0 auto; padding: 8px 16px 60px; }
.steps { list-style: none; display: flex; gap: 8px; padding: 0; margin: 0 0 18px; }
.steps li { flex: 1; display: flex; align-items: center; gap: 8px; font-size: 0.85rem; font-weight: 650; color: var(--muted); padding: 8px 10px; border-radius: 12px; background: var(--surface); border: 1px solid var(--line); }
.steps li.on { border-color: var(--brand); color: var(--brand-700); }
.steps li.done { color: var(--brand-700); background: var(--brand-50); border-color: var(--brand-100); }
.bubble { width: 26px; height: 26px; border-radius: 50%; display: grid; place-items: center; background: var(--line-2); flex: none; }
.on .bubble { background: var(--brand); color: #fff; box-shadow: 0 0 0 4px var(--brand-50); }
.done .bubble { background: var(--brand-100); color: var(--brand); }
.panel { padding: 32px; border-radius: 24px; }
.panel h1 { font-size: 1.6rem; letter-spacing: -0.03em; }
.panel > .muted { margin-top: 6px; }
.form { margin-top: 22px; }
.range { flex: 1; accent-color: var(--brand); }
.menu-row { display: flex; gap: 8px; }
.menu-row .price { width: 150px; flex: none; }
.add { align-self: flex-start; }
.existing { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 14px; }
.choices { display: grid; gap: 10px; margin-top: 20px; }
.choice {
  display: flex; align-items: center; gap: 14px; text-align: left; padding: 16px; border-radius: 14px; cursor: pointer; font: inherit;
  background: var(--surface); border: 1px solid var(--line); transition: border-color 0.15s, box-shadow 0.15s, transform 0.1s;
}
.choice:hover { border-color: var(--brand); box-shadow: var(--shadow); }
.choice b { display: block; font-size: 0.98rem; }
.choice small { color: var(--muted); }
.ci { width: 46px; height: 46px; border-radius: 14px; display: grid; place-items: center; flex: none; }
.t-blue { background: var(--info-50); color: var(--info); }
.t-green { background: var(--brand-50); color: var(--brand); }
.t-orange { background: var(--accent-50); color: var(--accent-700); }
.t-purple { background: var(--stockout-50); color: var(--c-stockout); }
.go { margin-left: auto; color: var(--muted); flex: none; }
.back { margin-top: 16px; }
@media (max-width: 520px) { .menu-row .price { width: 110px; } .panel { padding: 20px; } }
</style>
