<script setup lang="ts">
import { Sparkles, Camera, Leaf } from 'lucide-vue-next'
import Logo from './Logo.vue'
</script>

<template>
  <div class="auth">
    <section class="brand">
      <Logo light :size="40" />
      <div class="pitch">
        <h1>Masak secukupnya,<br />laku semuanya.</h1>
        <p>Rekomendasi porsi harian dari catatan penjualanmu sendiri — untuk kantin dan katering kecil yang ingin mengurangi makanan terbuang.</p>
      </div>
      <ul class="points">
        <li><span><Sparkles :size="18" /></span><div><b>Rekomendasi transparan</b><small>Dihitung dari riwayat penjualanmu, lengkap dengan alasannya.</small></div></li>
        <li><span><Camera :size="18" /></span><div><b>Buku catatan jadi data</b><small>Impor CSV, isi tabel, atau foto buku lewat aplikasi Android.</small></div></li>
        <li><span><Leaf :size="18" /></span><div><b>Tidak terjual ≠ terbuang</b><small>Sisa yang masih layak dicatat terpisah dari yang benar-benar dibuang.</small></div></li>
      </ul>
      <div class="blob b1" /><div class="blob b2" />
    </section>
    <section class="form-side">
      <div class="form-box">
        <div class="mobile-logo"><Logo :size="40" /></div>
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
.pitch { margin-top: auto; max-width: 520px; position: relative; z-index: 1; }
.pitch h1 { font-size: 2.6rem; font-weight: 800; color: #fff; letter-spacing: -0.035em; line-height: 1.12; }
.pitch p { margin-top: 16px; font-size: 1.02rem; color: rgba(255, 255, 255, 0.82); line-height: 1.6; }
.points { list-style: none; padding: 0; margin: 0 0 8px; display: grid; gap: 12px; max-width: 520px; position: relative; z-index: 1; }
.points li { display: flex; gap: 14px; align-items: flex-start; background: rgba(255, 255, 255, 0.08); border: 1px solid rgba(255, 255, 255, 0.12); padding: 14px 16px; border-radius: 16px; }
.points span { width: 36px; height: 36px; border-radius: 10px; background: rgba(255, 255, 255, 0.14); display: grid; place-items: center; flex: none; color: var(--accent-100); }
.points b { display: block; color: #fff; font-size: 0.95rem; }
.points small { color: rgba(255, 255, 255, 0.75); }
.blob { position: absolute; border-radius: 50%; }
.b1 { width: 420px; height: 420px; background: #fff; opacity: 0.06; right: -140px; top: -140px; }
.b2 { width: 170px; height: 170px; background: var(--accent); opacity: 0.9; right: 60px; top: 220px; }
.form-side { display: grid; place-items: center; padding: 40px 24px; }
.form-box { width: min(420px, 100%); }
.mobile-logo { display: none; margin-bottom: 24px; }
@media (max-width: 960px) {
  .auth { grid-template-columns: 1fr; }
  .brand { display: none; }
  .mobile-logo { display: block; }
}
</style>
