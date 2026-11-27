<script setup lang="ts">
import Logo from './Logo.vue'
</script>

<template>
  <div class="auth">
    <section class="brand">
      <RouterLink to="/" aria-label="Tentang SajiTepat"><Logo light :size="40" /></RouterLink>
      <div class="pitch">
        <h1>Masak secukupnya,<br />laku semuanya.</h1>
        <p>Rekomendasi porsi harian dari catatan penjualanmu sendiri.</p>
      </div>
      <div class="blob b1" /><div class="blob b2" />
    </section>
    <section class="form-side">
      <div class="form-box">
        <div class="mobile-logo"><RouterLink to="/" aria-label="Tentang SajiTepat"><Logo stacked :size="64" /></RouterLink></div>
        <slot />
      </div>
    </section>
  </div>
</template>

<style scoped>
.auth { min-height: 100vh; display: grid; grid-template-columns: 1.05fr 1fr; }
.brand {
  position: relative; overflow: hidden; color: #eaf6ef; padding: 48px 56px; display: flex; flex-direction: column; gap: 40px;
  background: linear-gradient(145deg, var(--brand-700) 0%, var(--brand) 100%);
}
.pitch { margin: auto 0; max-width: 520px; position: relative; z-index: 1; }
.pitch h1 { font-size: 2.6rem; font-weight: 800; color: #fff; letter-spacing: -0.035em; line-height: 1.12; }
.pitch p { margin-top: 16px; font-size: 1.02rem; color: rgba(255, 255, 255, 0.82); line-height: 1.6; }
.blob { position: absolute; border-radius: 50%; }
.b1 { width: 420px; height: 420px; background: #fff; opacity: 0.06; right: -140px; top: -140px; }
.b2 { width: 170px; height: 170px; background: var(--accent); opacity: 0.9; right: 60px; top: 220px; }
.form-side { display: grid; place-items: center; padding: 40px 24px; }
.form-box { width: min(420px, 100%); }
.mobile-logo { display: none; margin-bottom: 28px; text-align: center; }
.mobile-logo a:hover { text-decoration: none; }
@media (max-width: 960px) {
  .auth { grid-template-columns: 1fr; }
  .brand { display: none; }
  .mobile-logo { display: block; }
}
</style>
