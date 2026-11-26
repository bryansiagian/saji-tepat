<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  LayoutDashboard, CalendarDays, ClipboardCheck, History, Upload, UtensilsCrossed, Settings, LogOut, Menu as MenuIcon, X, FlaskConical, Camera,
} from 'lucide-vue-next'
import Logo from './Logo.vue'
import { useAuth } from '../stores/auth'

const auth = useAuth()
const router = useRouter()
const open = ref(false)

const groups = [
  {
    title: 'Utama',
    items: [
      { to: '/', label: 'Dashboard', icon: LayoutDashboard, short: 'Beranda' },
      { to: '/rencana', label: 'Rencana Produksi', icon: CalendarDays, short: 'Rencana' },
      { to: '/rekap', label: 'Rekap Harian', icon: ClipboardCheck, short: 'Rekap' },
      { to: '/riwayat', label: 'Riwayat', icon: History, short: 'Riwayat' },
    ],
  },
  {
    title: 'Data',
    items: [
      { to: '/menu', label: 'Menu', icon: UtensilsCrossed, short: 'Menu' },
      { to: '/impor', label: 'Impor CSV', icon: Upload, short: 'Impor' },
    ],
  },
]
const nav = groups.flatMap((g) => g.items)
const bottomNav = computed(() => nav.filter((n) => ['/', '/rencana', '/rekap', '/riwayat', '/menu'].includes(n.to)))
const storeInitials = computed(() =>
  (auth.store?.name || '?')
    .replace(/^(warung makan|warung|kantin|katering|rumah makan)\s+/i, '')
    .split(/\s+/)
    .map((w) => w[0])
    .filter(Boolean)
    .slice(0, 2)
    .join('')
    .toUpperCase(),
)

async function logout() {
  await auth.logout()
  router.push({ name: 'login' })
}
</script>

<template>
  <div class="shell">
    <aside class="side" :class="{ open }">
      <div class="side-top">
        <Logo :size="38" />
        <button class="btn btn-ghost btn-icon close" aria-label="Tutup menu" @click="open = false"><X :size="18" /></button>
      </div>
      <RouterLink to="/pengaturan" class="store" title="Pengaturan toko" @click="open = false">
        <span class="store-av">{{ storeInitials }}</span>
        <span class="store-text">
          <span class="store-name">{{ auth.store?.name }}</span>
          <span class="store-sub">{{ auth.user?.name }} · {{ auth.store?.timezone }}</span>
        </span>
      </RouterLink>
      <span v-if="auth.isSimulation" class="simulasi-tag sim"><FlaskConical :size="12" /> Data simulasi</span>
      <nav>
        <div v-for="g in groups" :key="g.title" class="group">
          <div class="group-title">{{ g.title }}</div>
          <RouterLink v-for="n in g.items" :key="n.to" :to="n.to" class="nav-item" :exact-active-class="n.to === '/' ? 'active' : ''"
            :active-class="n.to === '/' ? '' : 'active'" @click="open = false">
            <component :is="n.icon" :size="20" />
            <span>{{ n.label }}</span>
          </RouterLink>
        </div>
      </nav>
      <div class="promo">
        <span class="icon-box promo-ic"><Camera :size="18" /></span>
        <b>Punya buku catatan?</b>
        <p>Foto halaman buku lewat aplikasi Android. Datanya masuk ke riwayat setelah kamu periksa.</p>
      </div>
      <div class="side-foot">
        <RouterLink to="/pengaturan" class="nav-item" active-class="active" @click="open = false"><Settings :size="20" /><span>Pengaturan</span></RouterLink>
        <button class="nav-item as-btn" @click="logout"><LogOut :size="20" /><span>Keluar</span></button>
      </div>
    </aside>
    <div v-if="open" class="scrim" @click="open = false" />

    <div class="main">
      <header class="topbar">
        <button class="btn btn-ghost btn-icon" aria-label="Buka menu" @click="open = true"><MenuIcon :size="20" /></button>
        <Logo :size="30" />
        <span v-if="auth.isSimulation" class="simulasi-tag"><FlaskConical :size="12" /> Simulasi</span>
      </header>
      <RouterView v-slot="{ Component }">
        <Transition name="fade" mode="out-in">
          <component :is="Component" />
        </Transition>
      </RouterView>
    </div>

    <nav class="bottom">
      <RouterLink v-for="n in bottomNav" :key="n.to" :to="n.to" class="b-item" :exact-active-class="n.to === '/' ? 'active' : ''"
        :active-class="n.to === '/' ? '' : 'active'">
        <span class="b-ind"><component :is="n.icon" :size="21" /></span>
        <span>{{ n.short }}</span>
      </RouterLink>
    </nav>
  </div>
</template>

<style scoped>
.shell { display: flex; min-height: 100vh; }
.side {
  width: 264px; flex: none; position: sticky; top: 0; height: 100vh; display: flex; flex-direction: column; overflow-y: auto;
  background: var(--surface); border-right: 1px solid var(--line); padding: 22px 16px 18px; gap: 18px;
}
.side-top { display: flex; align-items: center; justify-content: space-between; padding: 0 6px; }
.close { display: none; }
.store {
  display: flex; align-items: center; gap: 10px; padding: 10px 12px; border-radius: 14px; background: var(--surface-2);
  border: 1px solid var(--line); text-decoration: none !important; color: inherit; transition: border-color 0.15s;
}
.store:hover { border-color: var(--line-strong); }
.store-av { width: 34px; height: 34px; border-radius: 50%; background: var(--accent-100); color: var(--accent-700); display: grid; place-items: center; font-weight: 800; font-size: 0.8rem; flex: none; }
.store-text { display: flex; flex-direction: column; min-width: 0; }
.store-name { font-weight: 700; font-size: 0.88rem; line-height: 1.3; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: var(--ink); }
.store-sub { font-size: 0.75rem; color: var(--muted); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.sim { align-self: flex-start; margin-top: -8px; }
nav { display: flex; flex-direction: column; gap: 14px; }
.group { display: flex; flex-direction: column; gap: 2px; }
.group-title { font-size: 0.7rem; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); padding: 0 12px 6px; }
.nav-item {
  display: flex; align-items: center; gap: 12px; padding: 10px 12px; border-radius: 11px; width: 100%;
  color: var(--ink-2); font-weight: 550; font-size: 0.92rem; text-decoration: none !important; transition: background 0.15s, color 0.15s;
}
.nav-item.as-btn { border: 0; background: none; font: inherit; font-weight: 550; font-size: 0.92rem; cursor: pointer; text-align: left; }
.nav-item:hover { background: var(--surface-2); color: var(--ink); }
.nav-item.active { background: var(--brand-50); color: var(--brand-700); font-weight: 700; }
.nav-item.active svg { color: var(--brand); }
.promo { margin-top: auto; padding: 16px; border-radius: 16px; background: var(--accent-50); border: 1px solid var(--accent-100); display: flex; flex-direction: column; gap: 8px; }
.promo-ic { background: var(--accent-100); color: var(--accent-700); }
.promo b { font-size: 0.88rem; }
.promo p { font-size: 0.78rem; color: var(--ink-2); line-height: 1.45; }
.side-foot { display: flex; flex-direction: column; gap: 2px; padding-top: 10px; border-top: 1px solid var(--line); }
.main { flex: 1; min-width: 0; }
.topbar { display: none; }
.bottom { display: none; }
.scrim { display: none; }

@media (max-width: 860px) {
  .side { position: fixed; left: 0; z-index: 50; transform: translateX(-100%); transition: transform 0.22s ease; box-shadow: var(--shadow-lg); }
  .side.open { transform: none; }
  .close { display: inline-flex; }
  .scrim { display: block; position: fixed; inset: 0; background: rgba(15, 20, 18, 0.4); z-index: 40; }
  .topbar {
    display: flex; align-items: center; gap: 10px; position: sticky; top: 0; z-index: 20;
    padding: 10px 14px; background: rgba(247, 244, 238, 0.92); backdrop-filter: blur(8px); border-bottom: 1px solid var(--line);
  }
  .topbar .simulasi-tag { margin-left: auto; }
  .bottom {
    display: grid; grid-template-columns: repeat(5, 1fr); position: fixed; bottom: 0; left: 0; right: 0; z-index: 30;
    background: var(--surface); border-top: 1px solid var(--line); padding: 8px 4px calc(10px + env(safe-area-inset-bottom));
    box-shadow: 0 -2px 16px rgba(15, 51, 35, 0.08);
  }
  .b-item { display: flex; flex-direction: column; align-items: center; gap: 3px; font-size: 0.72rem; font-weight: 600; color: var(--muted); text-decoration: none !important; }
  .b-ind { width: 52px; height: 30px; border-radius: 999px; display: grid; place-items: center; transition: background 0.15s; }
  .b-item.active { color: var(--brand); font-weight: 800; }
  .b-item.active .b-ind { background: var(--brand-50); }
}
</style>
