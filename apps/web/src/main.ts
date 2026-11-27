import { createApp } from 'vue'
import { createPinia } from 'pinia'
import './style.css'
import App from './App.vue'
import router from './router'
import { setUnauthorizedHandler } from './api/client'
import { useAuth } from './stores/auth'

const app = createApp(App)
const pinia = createPinia()
app.use(pinia).use(router)

setUnauthorizedHandler(() => {
  useAuth(pinia).reset()
  if (router.currentRoute.value.name !== 'login') router.push({ name: 'login' })
})

app.mount('#app')

// Tutup animasi pembuka (index.html) setelah halaman pertama siap DAN animasi logo selesai (±2,6 dtk).
const SPLASH_MS = window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 300 : 2600
router.isReady().finally(() => {
  const splash = document.getElementById('splash')
  if (!splash) return
  const wait = Math.max(0, SPLASH_MS - performance.now())
  setTimeout(() => {
    splash.classList.add('hide')
    setTimeout(() => splash.remove(), 500)
  }, wait)
})
