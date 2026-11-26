import vue from '@vitejs/plugin-vue'
import { defineConfig } from 'vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [vue()],
  // API hanya mengizinkan origin http://localhost:5173 (CORS). Jangan pindah port diam-diam:
  // bila 5173 sudah dipakai, Vite berhenti dengan pesan jelas alih-alih membuka 5174 yang akan ditolak API.
  server: { port: 5173, strictPort: true },
})
