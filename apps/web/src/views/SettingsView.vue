<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { Save, LogOut, ShieldCheck, Store, Server, ArrowRight, LogIn, UserPlus, UtensilsCrossed, NotebookPen, Trash2, Upload, CalendarCheck, Camera, Settings2, FlaskConical } from 'lucide-vue-next'
import { api, errMsg, API_BASE } from '../api/client'
import type { AuditEvent } from '../api/types'
import { useAuth } from '../stores/auth'
import { dayLong, isoDay } from '../lib/format'
import { toast } from '../lib/toast'

const auth = useAuth()
const router = useRouter()
const name = ref(auth.store?.name || '')
const buffer = ref(auth.store?.buffer_percent ?? 0)
const saving = ref(false)
const events = ref<AuditEvent[]>([])

const EVENT_LABEL: Record<string, string> = {
  'auth.register': 'Mendaftar', 'auth.login': 'Masuk', 'store.update': 'Mengubah pengaturan toko',
  'menu.create': 'Menambah menu', 'menu.update': 'Mengubah menu', 'menu.deleted': 'Menghapus menu', 'menu.deactivated': 'Menonaktifkan menu',
  'daily_record.created': 'Menambah rekap', 'daily_record.updated': 'Mengubah rekap', 'daily_record.delete': 'Menghapus rekap',
  'import.commit': 'Menyimpan impor CSV', 'recommendation.decide': 'Memutuskan rencana produksi',
  'ledger_scan.create': 'Mengunggah foto buku', 'ledger_scan.confirm': 'Mengonfirmasi hasil scan', 'seed.simulation': 'Membuat data simulasi',
}

onMounted(async () => {
  try { events.value = (await api.get<{ events: AuditEvent[] }>('/api/v1/audit-events')).events } catch { /* abaikan */ }
})

async function save() {
  saving.value = true
  try {
    await auth.updateStore({ name: name.value, buffer_percent: buffer.value })
    toast('Pengaturan disimpan. Rekomendasi yang belum diputuskan akan memakai buffer baru.')
  } catch (e) {
    toast(errMsg(e), 'error')
  } finally {
    saving.value = false
  }
}

function describe(e: AuditEvent) {
  const m = e.metadata as Record<string, unknown>
  if (e.type.startsWith('daily_record')) return `${m.business_date ?? ''} · sumber ${m.source ?? '-'}`
  if (e.type === 'import.commit') return `${m.created ?? 0} baru, ${m.replaced ?? 0} diganti, ${m.skipped ?? 0} dilewati`
  if (e.type === 'recommendation.decide') return m.overridden ? `diubah: ${m.recommended ?? '—'} → ${m.final}` : `disetujui: ${m.final}`
  return ''
}

const initials = (n: string) => n.replace(/^(warung makan|warung|kantin|katering|rumah makan)\s+/i, '').split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
function iconFor(t: string) {
  if (t.startsWith('auth.login')) return LogIn
  if (t.startsWith('auth')) return UserPlus
  if (t.startsWith('store')) return Settings2
  if (t.startsWith('menu')) return UtensilsCrossed
  if (t.includes('delete')) return Trash2
  if (t.startsWith('daily_record')) return NotebookPen
  if (t.startsWith('import')) return Upload
  if (t.startsWith('recommendation')) return CalendarCheck
  if (t.startsWith('ledger')) return Camera
  if (t.startsWith('seed')) return FlaskConical
  return NotebookPen
}
function tone(t: string) {
  if (t.includes('delete') || t.includes('deactivated')) return 't-red'
  if (t.includes('update') || t.startsWith('ledger')) return 't-orange'
  if (t.startsWith('auth') || t.startsWith('store')) return 't-blue'
  if (t.startsWith('seed')) return 't-grey'
  return 't-green'
}
const timeOnly = (iso: string) => new Date(iso).toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' })
const grouped = computed(() => {
  const out: { day: string; items: AuditEvent[] }[] = []
  for (const e of events.value) {
    const day = dayLong(isoDay(new Date(e.created_at)))
    const last = out[out.length - 1]
    if (last && last.day === day) last.items.push(e)
    else out.push({ day, items: [e] })
  }
  return out
})

async function logout() {
  await auth.logout()
  router.push({ name: 'login' })
}
</script>

<template>
  <div class="page">
    <div class="page-head"><div><h1>Pengaturan</h1><p>Pengaturan toko, akun, dan jejak perubahan data.</p></div></div>
    <div class="grid grid-3">
      <div class="stack">
        <section class="card profile">
          <div class="pf">
            <span class="pf-av">{{ initials(auth.store?.name || '?') }}</span>
            <div>
              <b>{{ auth.store?.name }}</b>
              <small>{{ auth.user?.name }} · {{ auth.user?.email }}</small>
            </div>
          </div>
          <div class="pf-sec"><ShieldCheck :size="16" /> Data toko kamu terisolasi di server dan tidak bisa diakses toko lain.</div>
        </section>

        <section class="card">
          <div class="card-head"><div><h2>Toko</h2><p>Dipakai di rekomendasi dan laporan</p></div><span class="icon-box ib-g"><Store :size="18" /></span></div>
          <div class="stack">
            <div class="field"><label for="sn">Nama usaha</label><input id="sn" v-model="name" class="input" /></div>
            <div class="field">
              <label for="buf">Buffer produksi</label>
              <div class="row"><input id="buf" v-model.number="buffer" type="range" min="0" max="30" class="range" /><span class="badge green num">{{ buffer }}%</span></div>
              <div class="example">Estimasi <b class="num">40</b> porsi <ArrowRight :size="14" /> disarankan <b class="num">{{ Math.ceil(40 * (1 + buffer / 100)) }}</b> porsi</div>
              <span class="hint">Buffer besar mengurangi risiko kehabisan, tetapi menambah potensi sisa.</span>
            </div>
            <div class="field"><label>Zona waktu</label><input class="input" :value="auth.store?.timezone" disabled /></div>
            <button class="btn btn-primary" :disabled="saving" @click="save"><Save :size="16" /> Simpan pengaturan</button>
          </div>
        </section>

        <section class="card">
          <div class="card-head"><div><h2>Koneksi</h2><p>Alamat server API</p></div><span class="icon-box ib-b"><Server :size="18" /></span></div>
          <code>{{ API_BASE }}</code>
          <button class="btn btn-ghost btn-block logout" @click="logout"><LogOut :size="16" /> Keluar dari akun</button>
        </section>
      </div>

      <section class="card pad-0 span-2">
        <div class="card-head pad"><div><h2>Log audit</h2><p>100 aktivitas terakhir, termasuk setiap perubahan data riwayat.</p></div><span class="badge">{{ events.length }} aktivitas</span></div>
        <div class="audit">
          <template v-for="g in grouped" :key="g.day">
            <div class="a-day">{{ g.day }}</div>
            <div v-for="e in g.items" :key="e.id" class="a-row">
              <span class="icon-box a-ic" :class="tone(e.type)"><component :is="iconFor(e.type)" :size="16" /></span>
              <div class="a-t">
                <b>{{ EVENT_LABEL[e.type] || e.type }}</b>
                <span v-if="describe(e)" class="muted small">{{ describe(e) }}</span>
              </div>
              <span class="a-meta">{{ e.actor_name || 'Sistem' }}<br />{{ timeOnly(e.created_at) }}</span>
            </div>
          </template>
          <p v-if="!events.length" class="muted empty">Belum ada aktivitas.</p>
        </div>
      </section>
    </div>
  </div>
</template>

<style scoped>
.profile { display: flex; flex-direction: column; gap: 14px; background: linear-gradient(145deg, var(--brand-700), var(--brand)); border: 0; color: #fff; }
.pf { display: flex; gap: 12px; align-items: center; }
.pf-av { width: 48px; height: 48px; border-radius: 14px; background: var(--accent-100); color: var(--accent-700); display: grid; place-items: center; font-weight: 800; flex: none; }
.pf div { display: flex; flex-direction: column; min-width: 0; }
.pf b { font-size: 1.02rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pf small { color: rgba(255, 255, 255, 0.78); font-size: 0.8rem; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pf-sec { display: flex; gap: 8px; align-items: flex-start; font-size: 0.8rem; background: rgba(255, 255, 255, 0.12); padding: 10px 12px; border-radius: 12px; line-height: 1.45; }
.pf-sec svg { flex: none; margin-top: 1px; }
.ib-g { background: var(--brand-50); color: var(--brand); }
.ib-b { background: var(--info-50); color: var(--info); }
.range { flex: 1; accent-color: var(--brand); }
.example { display: flex; align-items: center; gap: 5px; padding: 10px 12px; border-radius: 12px; background: var(--accent-50); color: var(--accent-700); font-size: 0.82rem; flex-wrap: wrap; }
.example b { color: var(--ink); }
.logout { margin-top: 14px; }
code { display: block; background: var(--surface-2); border: 1px solid var(--line); padding: 8px 10px; border-radius: 10px; font-size: 0.8rem; word-break: break-all; }
.pad { padding: 20px 22px 8px; }
.audit { padding: 0 22px 18px; max-height: 760px; overflow-y: auto; }
.a-day { position: sticky; top: 0; background: var(--surface); padding: 12px 0 6px; font-size: 0.72rem; font-weight: 800; letter-spacing: 0.07em; text-transform: uppercase; color: var(--muted); }
.a-row { display: flex; gap: 12px; align-items: center; padding: 10px 0; border-bottom: 1px solid var(--line-2); }
.a-ic { width: 34px; height: 34px; }
.a-t { flex: 1; display: flex; flex-direction: column; min-width: 0; font-size: 0.88rem; }
.a-meta { text-align: right; font-size: 0.75rem; color: var(--muted); line-height: 1.4; white-space: nowrap; }
.t-green { background: var(--brand-50); color: var(--brand); }
.t-orange { background: var(--accent-50); color: var(--accent-700); }
.t-red { background: var(--danger-50); color: var(--danger); }
.t-blue { background: var(--info-50); color: var(--info); }
.t-grey { background: var(--surface-2); color: var(--ink-2); }
.empty { padding: 20px 0; }
</style>
