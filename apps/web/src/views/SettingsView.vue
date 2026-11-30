<script setup lang="ts">
import { reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Save, LogOut, ArrowRight, Store, KeyRound, Eye, EyeOff, Camera, Trash2, Link2 } from 'lucide-vue-next'
import PhotoPicker from '../components/PhotoPicker.vue'
import HelpTip from '../components/HelpTip.vue'
import GoogleSignInButton from '../components/GoogleSignInButton.vue'
import { api, ApiError, errMsg, photoForm } from '../api/client'
import type { Store as StoreT } from '../api/types'
import { useAuth } from '../stores/auth'
import { toast } from '../lib/toast'

const auth = useAuth()
const router = useRouter()
const ownerName = ref(auth.user?.name || '')
const name = ref(auth.store?.name || '')
const buffer = ref(auth.store?.buffer_percent ?? 5)
const timezone = ref(auth.store?.timezone || 'Asia/Jakarta')
const fieldErr = ref<Record<string, string>>({})
/** Zona waktu menentukan tanggal "hari ini" untuk rekap & rencana (bukan untuk menampilkan jam). */
const zones = [
  { v: 'Asia/Jakarta', l: 'WIB (Jawa, Sumatra, Kalimantan Barat/Tengah)' },
  { v: 'Asia/Makassar', l: 'WITA (Bali, NTB, NTT, Sulawesi, Kalimantan Selatan/Timur/Utara)' },
  { v: 'Asia/Jayapura', l: 'WIT (Maluku, Papua)' },
]
const saving = ref(false)

const pw = reactive({ current: '', next: '', confirm: '' })
const pwErr = ref<Record<string, string>>({})
const pwBusy = ref(false)
const showPw = ref(false)
const googleBusy = ref(false)
const googleErr = ref('')
const revBusy = ref(false)

async function toggleRevenue(e: Event) {
  const checked = (e.target as HTMLInputElement).checked
  revBusy.value = true
  try {
    await auth.updateStore({ show_revenue: checked })
    toast(checked ? 'Perkiraan omzet ditampilkan.' : 'Perkiraan omzet disembunyikan.')
  } catch (err) {
    ;(e.target as HTMLInputElement).checked = !!auth.store?.show_revenue
    toast(errMsg(err), 'error')
  } finally {
    revBusy.value = false
  }
}

// ---------- Foto profil toko ----------
const photoBusy = ref(false)
const picker = ref<{ open: () => void } | null>(null)
function pickStorePhoto() {
  picker.value?.open()
}
async function setPhoto(file: File) {
  photoBusy.value = true
  try {
    auth.store = await api.uploadPut<StoreT>('/api/v1/store/photo', photoForm(file))
    toast('Foto toko diperbarui.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    photoBusy.value = false
  }
}
async function removePhoto() {
  photoBusy.value = true
  try {
    auth.store = await api.del<StoreT>('/api/v1/store/photo')
    toast('Foto toko dihapus.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    photoBusy.value = false
  }
}

async function save() {
  fieldErr.value = {}
  const nextOwner = ownerName.value.trim()
  const nextStore = name.value.trim()
  if (!nextOwner) fieldErr.value.owner_name = 'Nama pemilik wajib diisi.'
  if (!nextStore) fieldErr.value.name = 'Nama usaha wajib diisi.'
  if (Object.keys(fieldErr.value).length) return

  saving.value = true
  let updatingOwner = false
  try {
    if (nextOwner !== (auth.user?.name || '')) {
      updatingOwner = true
      await auth.updateMe({ name: nextOwner })
      updatingOwner = false
    }
    await auth.updateStore({ name: nextStore, buffer_percent: buffer.value, timezone: timezone.value })
    ownerName.value = nextOwner
    name.value = nextStore
    toast('Pengaturan disimpan.')
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) {
      fieldErr.value = updatingOwner && e.fields.name ? { owner_name: e.fields.name } : e.fields
    }
    toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}

async function changePassword() {
  pwErr.value = {}
  const hasPassword = auth.user?.has_password !== false
  if (pw.next.length < 8) pwErr.value.new_password = 'Minimal 8 karakter.'
  else if (pw.next !== pw.confirm) pwErr.value.confirm = 'Konfirmasi tidak sama.'
  if (hasPassword && !pw.current) pwErr.value.current_password = 'Isi kata sandi saat ini.'
  if (Object.keys(pwErr.value).length) return
  pwBusy.value = true
  try {
    await api.post('/api/v1/auth/password', { current_password: pw.current, new_password: pw.next })
    if (auth.user) auth.user.has_password = true
    Object.assign(pw, { current: '', next: '', confirm: '' })
    toast(hasPassword ? 'Kata sandi berhasil diubah.' : 'Kata sandi berhasil dibuat.')
  } catch (e) {
    if (e instanceof ApiError && Object.keys(e.fields).length) pwErr.value = e.fields
    else toast(errMsg(e), 'error')
  } finally {
    pwBusy.value = false
  }
}

async function onLinkGoogle(idToken: string) {
  googleErr.value = ''
  googleBusy.value = true
  try {
    await auth.linkGoogle(idToken)
    toast('Akun Google berhasil ditautkan.')
  } catch (e) {
    googleErr.value = errMsg(e)
    toast(googleErr.value, 'error')
  } finally {
    googleBusy.value = false
  }
}

async function logout() {
  await auth.logout()
  router.push({ name: 'login' })
}
</script>

<template>
  <div class="page narrow">
    <div class="page-head">
      <div class="title-help">
        <h1>Pengaturan</h1>
        <HelpTip
          title="Tentang Pengaturan"
          :items="[
            { label: 'Profil & Toko', text: 'Atur foto toko, nama pemilik, nama usaha, buffer produksi, dan zona waktu.' },
            { label: 'Buffer produksi', text: 'Cadangan porsi di atas estimasi dasar agar tidak cepat kehabisan saat ramai (0% berarti tanpa cadangan; langsung berlaku untuk saran Rencana Produksi berikutnya).' },
            { label: 'Zona waktu toko', text: 'Menentukan batas pergantian tanggal \'hari ini\' sesuai lokasi operasional (WIB/WITA/WIT) untuk Rekap Harian, Dashboard, dan Rencana Produksi.' },
            { label: 'Tampilkan perkiraan omzet', text: 'Secara default dimatikan. Jika diaktifkan, perkiraan omzet ditampilkan di Dashboard Web dan aplikasi mobile.' },
            { label: 'Keamanan', text: 'Tautkan akun Google atau ubah kata sandi akun kapan saja; sesi lain akan otomatis keluar saat sandi diganti.' },
          ]"
        />
      </div>
    </div>

    <section class="card profile">
      <PhotoPicker ref="picker" :url="auth.store?.photo_url" :size="64" :radius="18" :busy="photoBusy" label="Foto profil toko" compact @pick="setPhoto" @remove="removePhoto">
        <Store :size="26" />
      </PhotoPicker>
      <div class="pf-t">
        <b>{{ auth.store?.name }}</b>
        <small>{{ auth.user?.name }}</small>
      </div>
      <div class="pf-photo-acts">
        <button class="btn btn-ghost btn-sm" :disabled="photoBusy" @click="pickStorePhoto"><Camera :size="15" /> {{ auth.store?.photo_url ? 'Ganti foto' : 'Tambah foto' }}</button>
        <button v-if="auth.store?.photo_url" class="btn btn-ghost btn-sm danger-text" :disabled="photoBusy" @click="removePhoto"><Trash2 :size="15" /> Hapus</button>
      </div>
      <button class="btn btn-ghost" @click="logout"><LogOut :size="16" /> Keluar</button>
    </section>

    <div class="grid grid-2">
      <section class="card">
        <div class="card-head"><h2>Profil & Toko</h2></div>
        <div class="stack">
          <div class="field">
            <label for="un">Nama pemilik</label>
            <input id="un" v-model="ownerName" class="input" :class="{ invalid: fieldErr.owner_name }" @input="delete fieldErr.owner_name" />
            <span v-if="fieldErr.owner_name" class="err">{{ fieldErr.owner_name }}</span>
          </div>
          <div class="field">
            <label for="sn">Nama usaha</label>
            <input id="sn" v-model="name" class="input" :class="{ invalid: fieldErr.name }" @input="delete fieldErr.name" />
            <span v-if="fieldErr.name" class="err">{{ fieldErr.name }}</span>
          </div>
          <div class="field">
            <label class="label-help" for="buf">Buffer produksi
              <HelpTip
                size="sm"
                title="Tentang Buffer Produksi"
                :items="[
                  { label: 'Fungsi', text: 'Menambahkan cadangan porsi di atas estimasi dasar agar tidak cepat kehabisan saat ramai.' },
                  { label: 'Nilai 0%', text: 'Berarti tanpa cadangan tambahan (rekomendasi sama persis dengan estimasi).' },
                  { label: 'Dampak', text: 'Perubahan langsung memengaruhi rekomendasi baru di Rencana Produksi tanpa mengubah data riwayat.' },
                ]"
              />
            </label>
            <div class="row"><input id="buf" v-model.number="buffer" type="range" min="0" max="30" class="range" /><span class="badge green num">{{ buffer }}%</span></div>
            <div class="example">Estimasi <b class="num">40</b> porsi <ArrowRight :size="14" /> disarankan <b class="num">{{ Math.ceil(40 * (1 + buffer / 100)) }}</b> porsi</div>
          </div>
          <div class="field">
            <label class="label-help" for="tz">Zona waktu toko
              <HelpTip
                size="sm"
                title="Tentang Zona Waktu Toko"
                :items="[
                  { text: 'Menentukan batas pergantian tanggal untuk hari ini pada Rekap Harian, Dashboard, dan Rencana Produksi.' },
                  { text: 'Pilih WIB, WITA, atau WIT sesuai lokasi operasional tokomu.' },
                ]"
              />
            </label>
            <select id="tz" v-model="timezone" class="input">
              <option v-for="z in zones" :key="z.v" :value="z.v">{{ z.l }}</option>
              <option v-if="!zones.some((z) => z.v === timezone)" :value="timezone">{{ timezone }}</option>
            </select>
          </div>
          <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="16" /> Simpan</button>
        </div>
      </section>

      <div class="stack">
        <section class="card">
          <div class="card-head">
            <h2>Tampilan</h2>
          </div>
          <label class="toggle-row" :class="{ busy: revBusy }">
            <div class="tg-text">
              <b>Tampilkan perkiraan omzet</b>
              <small>Default nonaktif. Aktifkan untuk melihat estimasi omzet di Dashboard, Beranda, dan Riwayat.</small>
            </div>
            <input type="checkbox" class="switch" :checked="!!auth.store?.show_revenue" :disabled="revBusy" @change="toggleRevenue" />
          </label>
        </section>

        <section class="card">
          <div class="card-head">
            <h2>Akun Google</h2>
            <span class="badge" :class="auth.user?.google_email ? 'green' : ''">
              {{ auth.user?.google_email ? 'Tertaut' : 'Belum tertaut' }}
            </span>
          </div>
          <div class="stack">
            <template v-if="auth.user?.google_email">
              <div class="g-linked">
                <Link2 :size="18" class="g-ic" />
                <div class="g-info">
                  <b>{{ auth.user.google_email }}</b>
                  <small>Sudah tertaut — bisa dipakai masuk sekali klik tanpa mengetik kata sandi.</small>
                </div>
              </div>
            </template>
            <template v-else>
              <p class="muted small">
                Daftar sebelumnya tanpa Google? Tautkan akun Google kamu agar bisa masuk lebih mudah kapan saja.
              </p>
              <GoogleSignInButton text="continue_with" :disabled="googleBusy" @credential="onLinkGoogle" @error="(m) => (googleErr = m)" />
            </template>
            <span v-if="googleErr" class="err">{{ googleErr }}</span>
          </div>
        </section>

        <section class="card">
          <div class="card-head">
            <h2>{{ auth.user?.has_password === false ? 'Buat kata sandi' : 'Ubah kata sandi' }}</h2>
            <KeyRound :size="18" class="muted" />
          </div>
          <form class="stack" @submit.prevent="changePassword">
            <div v-if="auth.user?.has_password !== false" class="field">
              <label for="pc">Kata sandi saat ini</label>
              <input id="pc" v-model="pw.current" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.current_password }" autocomplete="current-password" />
              <span v-if="pwErr.current_password" class="err">{{ pwErr.current_password }}</span>
            </div>
            <div class="field">
              <label for="pn">Kata sandi baru</label>
              <input id="pn" v-model="pw.next" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.new_password }" autocomplete="new-password" placeholder="Minimal 8 karakter" />
              <span v-if="pwErr.new_password" class="err">{{ pwErr.new_password }}</span>
            </div>
            <div class="field">
              <label for="pk">Ulangi kata sandi baru</label>
              <input id="pk" v-model="pw.confirm" :type="showPw ? 'text' : 'password'" class="input" :class="{ invalid: pwErr.confirm }" autocomplete="new-password" />
              <span v-if="pwErr.confirm" class="err">{{ pwErr.confirm }}</span>
            </div>
            <div class="row between">
              <button type="button" class="show" @click="showPw = !showPw">
                <component :is="showPw ? EyeOff : Eye" :size="15" /> {{ showPw ? 'Sembunyikan' : 'Tampilkan' }}
              </button>
              <button class="btn btn-primary" :disabled="pwBusy">
                {{ pwBusy ? 'Menyimpan…' : (auth.user?.has_password === false ? 'Buat kata sandi' : 'Ubah kata sandi') }}
              </button>
            </div>
          </form>
        </section>
      </div>
    </div>
  </div>
</template>

<style scoped>
.narrow { max-width: 980px; }
.profile { display: flex; align-items: center; gap: 14px; margin-bottom: 16px; }
.pf-photo-acts { display: flex; gap: 6px; flex-wrap: wrap; }
.danger-text { color: var(--danger); }
.pf-av { width: 52px; height: 52px; border-radius: 16px; background: var(--brand-50); color: var(--brand); display: grid; place-items: center; flex: none; }
.pf-t { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.pf-t b { font-size: 1.05rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pf-t small { color: var(--muted); font-size: 0.84rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.range { flex: 1; accent-color: var(--brand); }
.example { display: flex; align-items: center; gap: 5px; padding: 10px 12px; border-radius: 12px; background: var(--accent-50); color: var(--accent-700); font-size: 0.82rem; flex-wrap: wrap; }
.example b { color: var(--ink); }
.show { display: inline-flex; align-items: center; gap: 6px; border: 0; background: none; font: inherit; font-size: 0.84rem; font-weight: 650; color: var(--muted); cursor: pointer; padding: 0; }
.g-linked { display: flex; align-items: center; gap: 12px; padding: 12px; border-radius: 14px; background: var(--brand-50); border: 1px solid var(--brand-100); }
.g-ic { color: var(--brand); flex: none; }
.g-info { display: flex; flex-direction: column; min-width: 0; }
.g-info b { font-size: 0.92rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.g-info small { font-size: 0.78rem; color: var(--brand-700); }
.toggle-row { display: flex; align-items: center; justify-content: space-between; gap: 14px; cursor: pointer; }
.toggle-row.busy { opacity: 0.65; cursor: wait; }
.tg-text { display: flex; flex-direction: column; gap: 3px; min-width: 0; }
.tg-text b { font-size: 0.94rem; }
.tg-text small { font-size: 0.8rem; color: var(--muted); line-height: 1.4; }
.switch {
  appearance: none; -webkit-appearance: none; flex: none;
  width: 44px; height: 24px; border-radius: 99px; background: var(--line-strong);
  position: relative; cursor: pointer; transition: background 0.18s ease;
}
.switch::after {
  content: ''; position: absolute; top: 3px; left: 3px;
  width: 18px; height: 18px; border-radius: 50%; background: #fff;
  box-shadow: 0 1px 3px rgba(0,0,0,0.22); transition: transform 0.18s ease;
}
.switch:checked { background: var(--brand); }
.switch:checked::after { transform: translateX(20px); }
</style>
