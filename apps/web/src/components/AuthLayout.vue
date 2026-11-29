<script setup lang="ts">
import { ArrowLeft } from 'lucide-vue-next'
import Logo from './Logo.vue'
</script>

<template>
  <div class="auth">
    <RouterLink to="/" class="back"><ArrowLeft :size="16" aria-hidden="true" /> Beranda</RouterLink>

    <!-- ================= Panel merek (desktop & header mobile) ================= -->
    <section class="brand" aria-label="Tentang SajiTepat">
      <div class="grid-bg" aria-hidden="true" />
      <div class="orb o1" aria-hidden="true" /><div class="orb o2" aria-hidden="true" />

      <div class="brand-center">
        <RouterLink to="/" class="hero-brand" aria-label="Beranda SajiTepat">
          <div class="logo-box" aria-hidden="true"><Logo mark animated :size="108" /></div>
          <span class="big-word">Saji<b>Tepat</b></span>
        </RouterLink>

        <div class="pitch">
          <h1>Masak secukupnya,<br /><span>laku semuanya.</span></h1>
          <p class="tagline">Rencana porsi harian berbasis pola penjualan tokomu.</p>
        </div>
      </div>

      <p class="foot">© 2026 Opsionalll x Piforrr</p>

      <!-- Pemisah gelombang vertikal (desktop) & horizontal (mobile) -->
      <svg class="wave" viewBox="0 0 120 1000" preserveAspectRatio="none" aria-hidden="true">
        <path d="M120,0 L120,1000 L42,1000 C88,780 0,620 52,380 C92,190 24,80 68,0 Z" />
      </svg>
      <svg class="wave-h" viewBox="0 0 1000 100" preserveAspectRatio="none" aria-hidden="true">
        <path d="M0,100 L1000,100 L1000,20 C750,95 300,-10 0,60 Z" />
      </svg>
    </section>

    <!-- ================= Form ================= -->
    <section class="form-side">
      <div class="form-box">
        <div class="card"><slot /></div>
      </div>
    </section>
  </div>
</template>

<style scoped>
.auth { position: relative; min-height: 100vh; min-height: 100dvh; display: grid; grid-template-columns: 1fr 1fr; background: var(--bg); }

/* ---------- panel merek ---------- */
.brand {
  position: relative; overflow: hidden; isolation: isolate; color: #eaf6ef;
  padding: 44px 104px 32px 56px; display: flex; flex-direction: column;
  background: radial-gradient(120% 80% at 0% 0%, #1b6b45 0%, var(--brand-700) 45%, var(--brand-900) 100%);
}
.grid-bg {
  position: absolute; inset: 0; z-index: -1; opacity: 0.3;
  background-image: linear-gradient(rgba(255, 255, 255, 0.06) 1px, transparent 1px), linear-gradient(90deg, rgba(255, 255, 255, 0.06) 1px, transparent 1px);
  background-size: 44px 44px;
  mask-image: radial-gradient(70% 60% at 40% 45%, #000 30%, transparent 80%);
}
.orb { position: absolute; z-index: -1; border-radius: 50%; filter: blur(60px); }
.o1 { width: 380px; height: 380px; right: -120px; top: -140px; background: rgba(232, 116, 59, 0.2); filter: blur(80px); }
.o2 { width: 320px; height: 320px; left: -120px; bottom: -80px; background: rgba(76, 175, 120, 0.32); }

.brand-center {
  margin: auto 0; display: flex; flex-direction: column; align-items: center; text-align: center; gap: 32px;
}

.hero-brand {
  display: inline-flex; flex-direction: column; align-items: center; gap: 18px;
  border-radius: 24px;
}
.hero-brand:hover { text-decoration: none; }
.hero-brand:focus-visible { outline: 2px solid #fff; outline-offset: 10px; }

/* Kotak membulat lembut agar logo tangan hijau tetap kontras di latar hijau (bukan lingkaran). */
.logo-box {
  width: 144px; height: 144px; border-radius: 32px; flex: none;
  display: grid; place-items: center;
  background: linear-gradient(145deg, #fffaf1 0%, #f6eddc 100%);
  box-shadow: 0 0 0 10px rgba(255, 255, 255, 0.07), 0 28px 60px -24px rgba(0, 0, 0, 0.5);
}
.big-word { font-size: 2rem; font-weight: 700; letter-spacing: -0.03em; color: #fff; line-height: 1; }
.big-word b { font-weight: 800; color: #fadcc8; }

.pitch { max-width: 420px; }
.pitch h1 { margin: 0 0 14px; font-size: clamp(2rem, 3vw, 2.6rem); font-weight: 800; color: #fff; letter-spacing: -0.04em; line-height: 1.1; }
.pitch h1 span { color: var(--accent-100); }
.tagline { margin: 0; font-size: 0.98rem; line-height: 1.55; color: rgba(255, 255, 255, 0.78); }

.foot { margin: 0; text-align: center; font-size: 0.8rem; color: rgba(255, 255, 255, 0.52); }

.wave {
  position: absolute; top: 0; right: -2px; height: 100%; width: clamp(56px, 6vw, 96px);
  fill: var(--bg); pointer-events: none; z-index: 1;
}
.wave-h {
  display: none; position: absolute; left: 0; bottom: -2px; width: 100%; height: 56px;
  fill: var(--bg); pointer-events: none; z-index: 1;
}

/* ---------- sisi form ---------- */
.form-side {
  position: relative; display: grid; place-items: center; padding: 72px 24px 40px;
  background: radial-gradient(50% 45% at 100% 0%, var(--brand-50) 0%, transparent 70%), radial-gradient(45% 35% at 100% 100%, var(--accent-50) 0%, transparent 70%), var(--bg);
}
.back {
  position: absolute; top: 22px; left: calc(50% + 24px); z-index: 3; display: inline-flex; align-items: center; gap: 6px;
  padding: 8px 12px; border-radius: 10px; color: var(--ink-2); font-weight: 600; font-size: 0.88rem;
}
.back:hover { background: rgba(0, 0, 0, 0.04); text-decoration: none; color: var(--ink); }
.back:focus-visible { outline: none; box-shadow: var(--focus); }
.form-box { width: min(440px, 100%); animation: rise 0.45s cubic-bezier(0.2, 0.7, 0.2, 1) both; }
.card {
  background: var(--surface); border: 1px solid var(--line); border-radius: 24px; padding: 36px 34px 30px;
  box-shadow: 0 1px 2px rgba(23, 33, 29, 0.04), 0 30px 60px -32px rgba(15, 51, 35, 0.28);
}
@keyframes rise { from { opacity: 0; transform: translateY(12px); } to { opacity: 1; transform: none; } }

@media (max-width: 960px) {
  .auth { grid-template-columns: 1fr; grid-template-rows: auto 1fr; }
  .back { top: 14px; left: 16px; color: rgba(255, 255, 255, 0.9); }
  .back:hover { background: rgba(255, 255, 255, 0.12); color: #fff; }
  .brand { padding: 54px 24px 72px; }
  .brand-center { gap: 0; }
  .hero-brand { gap: 14px; }
  .logo-box { width: 92px; height: 92px; border-radius: 24px; }
  .logo-box :deep(.mark) { width: 68px !important; height: 68px !important; }
  .big-word { font-size: 1.55rem; }
  .pitch, .foot, .wave { display: none; }
  .wave-h { display: block; }
  .form-side {
    margin-top: -18px; z-index: 2; padding: 0 20px 36px; place-items: start center;
    background: transparent;
  }
}
@media (max-width: 480px) {
  .card { padding: 26px 20px 22px; border-radius: 20px; }
}
@media (prefers-reduced-motion: reduce) {
  .form-box { animation: none; }
}
</style>
