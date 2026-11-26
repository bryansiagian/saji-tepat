import { createRouter, createWebHistory } from 'vue-router'
import { useAuth } from './stores/auth'

const router = createRouter({
  history: createWebHistory(),
  scrollBehavior: () => ({ top: 0 }),
  routes: [
    { path: '/masuk', name: 'login', component: () => import('./views/LoginView.vue'), meta: { guest: true, title: 'Masuk' } },
    { path: '/daftar', name: 'register', component: () => import('./views/RegisterView.vue'), meta: { guest: true, title: 'Daftar' } },
    { path: '/mulai', name: 'onboarding', component: () => import('./views/OnboardingView.vue'), meta: { title: 'Mulai' } },
    {
      path: '/',
      component: () => import('./components/AppShell.vue'),
      children: [
        { path: '', name: 'dashboard', component: () => import('./views/DashboardView.vue'), meta: { title: 'Beranda' } },
        { path: 'rencana', name: 'plan', component: () => import('./views/PlanView.vue'), meta: { title: 'Rencana Produksi' } },
        { path: 'rekap', name: 'recap', component: () => import('./views/RecapView.vue'), meta: { title: 'Rekap Harian' } },
        { path: 'riwayat', name: 'history', component: () => import('./views/HistoryView.vue'), meta: { title: 'Riwayat' } },
        { path: 'impor', name: 'import', component: () => import('./views/ImportView.vue'), meta: { title: 'Impor CSV' } },
        { path: 'menu', name: 'menus', component: () => import('./views/MenusView.vue'), meta: { title: 'Menu' } },
        { path: 'pengaturan', name: 'settings', component: () => import('./views/SettingsView.vue'), meta: { title: 'Pengaturan' } },
      ],
    },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuth()
  await auth.bootstrap()
  if (to.meta.guest) {
    return auth.isLoggedIn ? { name: 'dashboard' } : true
  }
  if (!auth.isLoggedIn) return { name: 'login', query: to.fullPath !== '/' ? { next: to.fullPath } : {} }
  if (to.name !== 'onboarding' && auth.store && !auth.store.onboarding_done) return { name: 'onboarding' }
  return true
})

router.afterEach((to) => {
  document.title = `${(to.meta.title as string) || 'SajiTepat'} · SajiTepat`
})

export default router
