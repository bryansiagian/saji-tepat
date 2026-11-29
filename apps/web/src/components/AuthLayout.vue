<script setup lang="ts">
import { ArrowLeft, Sparkles, ScanLine, ShieldCheck } from 'lucide-vue-next'
import Logo from './Logo.vue'

const points = [
  { i: Sparkles, t: 'Rekomendasi porsi harian', d: 'Dari pola penjualanmu sendiri, lengkap dengan alasannya.' },
  { i: ScanLine, t: 'Scan buku catatan', d: 'Foto halaman buku, AI membaca, kamu periksa.' },
  { i: ShieldCheck, t: 'Data tokomu aman', d: 'Hanya bisa diakses pemilik toko.' },
]
const bars = [62, 74, 58, 80, 70, 88, 76]
</script>

<template>
  <div class="auth">
    <!-- ================= Panel merek (desktop) ================= -->
    <section class="brand" aria-label="Tentang SajiTepat">
      <div class="grid-bg" aria-hidden="true" />
      <div class="orb o1" aria-hidden="true" /><div class="orb o2" aria-hidden="true" />

      <RouterLink to="/" class="brand-logo" aria-label="Beranda SajiTepat"><Logo light :size="40" /></RouterLink>

      <div class="pitch">
        <span class="kicker"><span class="dot" /> Untuk kantin &amp; katering kecil</span>
        <h1>Masak secukupnya,<br /><span>laku semuanya.</span></h1>
        <ul class="points">
          <li v-for="p in points" :key="p.t">
            <span class="pi"><component :is="p.i" :size="18" aria-hidden="true" /></span>
            <span><b>{{ p.t }}</b><small>{{ p.d }}</small></span>
          </li>
        </ul>
      </div>

      <!-- Kartu contoh rencana (ilustrasi) -->
      <div class="preview" aria-hidden="true">
        <div class="pv-head">
          <span class="pv-av">AG</span>
          <div><b>Ayam Geprek</b><small>Rencana besok (contoh)</small></div>
          <span class="pv-pill">Disarankan</span>
        </div>
        <div class="pv-num"><b>39</b> porsi</div>
        <div class="pv-bars">
          <i v-for="(h, k) in bars" :key="k" :style="{ height: h + '%' }" :class="{ last: k === bars.length - 1 }" />
        </div>
      </div>

      <p class="foot">© 2026 Opsionalll x Piforrr</p>
    </section>

    <!-- ================= Form ================= -->
    <section class="form-side">
      <RouterLink to="/" class="back"><ArrowLeft :size="16" aria-hidden="true" /> Beranda</RouterLink>
      <div class="form-box">
        <div class="mobile-logo"><RouterLink to="/" aria-label="Beranda SajiTepat"><Logo stacked :size="64" /></RouterLink></div>
        <div class="card"><slot /></div>
      </div>
    </section>
  </div>
</template>

<style scoped>
.auth { min-height: 100vh; min-height: 100dvh; display: grid; grid-template-columns: 1.05fr 1fr; background: var(--bg); }

/* ---------- panel merek ---------- */
.brand {
  position: relative; overflow: hidden; isolation: isolate; color: #eaf6ef;
  padding: 44px 56px 32px; display: flex; flex-direction: column; gap: 32px;
  background: radial-gradient(120% 80% at 0% 0%, #1b6b45 0%, var(--brand-700) 45%, var(--brand-900) 100%);
}
.grid-bg {
  position: absolute; inset: 0; z-index: -1; opacity: 0.35;
  background-image: linear-gradient(rgba(255, 255, 255, 0.06) 1px, transparent 1px), linear-gradient(90deg, rgba(255, 255, 255, 0.06) 1px, transparent 1px);
  background-size: 44px 44px;
  mask-image: radial-gradient(70% 60% at 30% 30%, #000 30%, transparent 80%);
}
.orb { position: absolute; z-index: -1; border-radius: 50%; filter: blur(60px); }
.o1 { width: 420px; height: 420px; right: -180px; top: -180px; background: rgba(232, 116, 59, 0.22); filter: blur(80px); }
.o2 { width: 320px; height: 320px; left: -120px; bottom: -80px; background: rgba(76, 175, 120, 0.35); }
.brand-logo { align-self: flex-start; border-radius: 12px; }
.brand-logo:hover { text-decoration: none; }
.brand-logo:focus-visible { outline: 2px solid #fff; outline-offset: 4px; }

.pitch { margin-top: auto; max-width: 500px; }
.kicker {
  display: inline-flex; align-items: center; gap: 8px; padding: 6px 12px; border-radius: 99px;
  background: rgba(255, 255, 255, 0.1); border: 1px solid rgba(255, 255, 255, 0.16);
  font-size: 0.8rem; font-weight: 700; color: #fff; backdrop-filter: blur(6px);
}
.dot { width: 7px; height: 7px; border-radius: 50%; background: var(--accent); box-shadow: 0 0 0 4px rgba(232, 116, 59, 0.25); }
.pitch h1 { margin: 18px 0 26px; font-size: clamp(2.2rem, 3.4vw, 2.9rem); font-weight: 800; color: #fff; letter-spacing: -0.04em; line-height: 1.08; }
.pitch h1 span { color: var(--accent-100); }
.points { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 16px; }
.points li { display: flex; gap: 12px; align-items: flex-start; }
.pi { width: 36px; height: 36px; flex: none; border-radius: 11px; display: grid; place-items: center; background: rgba(255, 255, 255, 0.1); border: 1px solid rgba(255, 255, 255, 0.14); color: var(--accent-100); }
.points b { display: block; color: #fff; font-size: 0.96rem; }
.points small { color: rgba(255, 255, 255, 0.72); font-size: 0.86rem; line-height: 1.45; }

.preview {
  align-self: flex-end; width: min(300px, 100%); margin-bottom: auto; padding: 16px;
  border-radius: 20px; background: rgba(255, 255, 255, 0.1); border: 1px solid rgba(255, 255, 255, 0.18);
  backdrop-filter: blur(14px); box-shadow: 0 30px 60px -30px rgba(0, 0, 0, 0.5);
  animation: float 7s ease-in-out infinite;
}
.pv-head { display: flex; align-items: center; gap: 10px; }
.pv-head div { flex: 1; display: flex; flex-direction: column; line-height: 1.25; }
.pv-head b { color: #fff; font-size: 0.92rem; }
.pv-head small { color: rgba(255, 255, 255, 0.65); font-size: 0.75rem; }
.pv-av { width: 34px; height: 34px; border-radius: 10px; display: grid; place-items: center; background: var(--accent-50); color: var(--accent-700); font-weight: 800; font-size: 0.78rem; }
.pv-pill { font-size: 0.7rem; font-weight: 800; padding: 3px 9px; border-radius: 99px; background: rgba(250, 220, 200, 0.18); color: var(--accent-100); }
.pv-num { margin: 12px 0 10px; color: rgba(255, 255, 255, 0.75); font-weight: 600; font-size: 0.9rem; }
.pv-num b { font-size: 2.1rem; color: #fff; letter-spacing: -0.04em; margin-right: 4px; }
.pv-bars { display: flex; align-items: flex-end; gap: 6px; height: 54px; }
.pv-bars i { flex: 1; border-radius: 5px 5px 2px 2px; background: rgba(255, 255, 255, 0.28); }
.pv-bars i.last { background: var(--accent); }
.foot { margin: 0; font-size: 0.8rem; color: rgba(255, 255, 255, 0.55); }
@keyframes float { 50% { transform: translateY(-8px); } }

/* ---------- sisi form ---------- */
.form-side {
  position: relative; display: grid; place-items: center; padding: 72px 24px 40px;
  background: radial-gradient(60% 50% at 100% 0%, var(--brand-50) 0%, transparent 70%), radial-gradient(50% 40% at 0% 100%, var(--accent-50) 0%, transparent 70%), var(--bg);
}
.back {
  position: absolute; top: 22px; left: 24px; display: inline-flex; align-items: center; gap: 6px;
  padding: 8px 12px; border-radius: 10px; color: var(--ink-2); font-weight: 600; font-size: 0.88rem;
}
.back:hover { background: rgba(0, 0, 0, 0.04); text-decoration: none; color: var(--ink); }
.back:focus-visible { outline: none; box-shadow: var(--focus); }
.form-box { width: min(440px, 100%); animation: rise 0.45s cubic-bezier(0.2, 0.7, 0.2, 1) both; }
.card {
  background: var(--surface); border: 1px solid var(--line); border-radius: 24px; padding: 36px 34px 30px;
  box-shadow: 0 1px 2px rgba(23, 33, 29, 0.04), 0 30px 60px -32px rgba(15, 51, 35, 0.28);
}
.mobile-logo { display: none; margin-bottom: 24px; text-align: center; }
.mobile-logo a:hover { text-decoration: none; }
@keyframes rise { from { opacity: 0; transform: translateY(12px); } to { opacity: 1; transform: none; } }

@media (max-width: 960px) {
  .auth { grid-template-columns: 1fr; }
  .brand { display: none; }
  .mobile-logo { display: block; }
  .form-side { padding-top: 64px; }
}
@media (max-width: 480px) {
  .card { padding: 26px 20px 22px; border-radius: 20px; }
}
@media (prefers-reduced-motion: reduce) {
  .preview, .form-box { animation: none; }
}
</style>
