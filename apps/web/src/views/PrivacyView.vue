<script setup lang="ts">
import Logo from '../components/Logo.vue'
</script>

<template>
  <main class="priv-page">
    <header class="priv-head">
      <RouterLink to="/" class="brand-link"><Logo :size="30" /></RouterLink>
      <RouterLink to="/masuk" class="btn btn-ghost btn-sm">Masuk</RouterLink>
    </header>

    <article class="card priv-card">
      <h1>Kebijakan Privasi SajiTepat</h1>
      <p class="muted">Terakhir diperbarui: November 2026</p>

      <section>
        <h2>1. Data yang Kami Kumpulkan</h2>
        <p>
          Saat Anda mendaftar atau masuk ke SajiTepat (termasuk melalui akun Google), kami menyimpan data akun dasar berupa
          <b>nama</b>, <b>alamat email</b>, serta pengenal akun Google unik Anda apabila Anda memilih masuk atau menautkan akun dengan Google.
          Kami juga menyimpan data operasional usaha yang Anda masukkan sendiri seperti nama usaha, daftar menu, foto menu/toko, dan catatan produksi serta penjualan harian.
        </p>
      </section>

      <section>
        <h2>2. Tujuan Penggunaan Data</h2>
        <ul>
          <li>Mengautentikasi akun dan menjaga keamanan sesi login Anda.</li>
          <li>Menghitung rekomendasi produksi harian khusus untuk toko Anda secara terpisah dari pengguna lain.</li>
          <li>Memproses foto buku catatan atau file Excel/CSV yang Anda unggah untuk membantu pengisian rekap penjualan.</li>
        </ul>
      </section>

      <section>
        <h2>3. Penyimpanan &amp; Keamanan</h2>
        <p>
          Data tiap toko diisolasi pada tingkat server sehingga tidak dapat diakses oleh pengguna atau toko lain.
          Kami tidak menjual, menyewakan, atau membagikan data penjualan dan informasi akun Anda kepada pihak ketiga untuk keperluan iklan.
        </p>
      </section>

      <section>
        <h2>4. Kontrol Akun &amp; Tautan Google</h2>
        <p>
          Anda dapat menautkan atau memutuskan tautan akun Google kapan saja melalui halaman <b>Pengaturan</b> di aplikasi web maupun Android (selama akun Anda sudah memiliki kata sandi cadangan).
        </p>
      </section>

      <section>
        <h2>5. Kontak</h2>
        <p>
          Jika Anda memiliki pertanyaan terkait privasi atau penghapusan data akun, silakan hubungi kami melalui email
          <a href="mailto:sajitepat@gmail.com">sajitepat@gmail.com</a>.
        </p>
      </section>
    </article>
  </main>
</template>

<style scoped>
.priv-page { max-width: 780px; margin: 0 auto; padding: 28px 20px 64px; }
.priv-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 22px; }
.brand-link { text-decoration: none; }
.priv-card { padding: 32px; display: flex; flex-direction: column; gap: 18px; }
.priv-card h1 { margin: 0; font-size: 1.75rem; letter-spacing: -0.03em; }
.priv-card h2 { margin: 0 0 8px; font-size: 1.05rem; color: var(--brand-700); }
.priv-card p, .priv-card li { color: var(--ink-2); font-size: 0.94rem; line-height: 1.65; }
.priv-card ul { margin: 0; padding-left: 20px; display: flex; flex-direction: column; gap: 6px; }
@media (max-width: 600px) { .priv-card { padding: 22px; } }
</style>
