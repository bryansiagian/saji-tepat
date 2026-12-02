<script setup lang="ts">
import { onUnmounted, reactive, ref } from "vue";
import { useRoute, useRouter } from "vue-router";
import { Mail, ArrowLeft, ShieldCheck, KeyRound } from "lucide-vue-next";
import AuthLayout from "../components/AuthLayout.vue";
import PasswordInput from "../components/PasswordInput.vue";
import { useAuth } from "../stores/auth";
import { api, ApiError, errMsg } from "../api/client";

const auth = useAuth();
const router = useRouter();
const route = useRoute();

const form = reactive({
  email: typeof route.query.email === "string" ? route.query.email : "",
  otp: "",
  password: "",
  confirm: "",
});
const fields = ref<Record<string, string>>({});
const error = ref("");
const loading = ref(false);
/** 1 = masukkan email, 2 = masukkan kode OTP, 3 = buat kata sandi baru. */
const step = ref<1 | 2 | 3>(1);
const sentTo = ref("");
const cooldown = ref(0);
let timer: ReturnType<typeof setInterval> | undefined;

function startCooldown(sec: number) {
  cooldown.value = sec;
  clearInterval(timer);
  timer = setInterval(() => {
    cooldown.value -= 1;
    if (cooldown.value <= 0) clearInterval(timer);
  }, 1000);
}
onUnmounted(() => clearInterval(timer));

function fail(e: unknown) {
  if (e instanceof ApiError && Object.keys(e.fields).length) {
    fields.value = e.fields;
    if (e.fields.email) step.value = 1;
    else if (e.fields.otp) step.value = 2;
  } else error.value = errMsg(e);
}

async function sendOtp() {
  error.value = "";
  fields.value = {};
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(form.email.trim())) {
    fields.value = { email: "Email tidak valid." };
    return;
  }
  loading.value = true;
  try {
    const r = await api.post<{ email: string; resend_after_seconds: number }>(
      "/api/v1/auth/password/forgot",
      { email: form.email.trim() },
    );
    sentTo.value = r.email;
    form.otp = "";
    step.value = 2;
    startCooldown(r.resend_after_seconds);
  } catch (e) {
    fail(e);
  } finally {
    loading.value = false;
  }
}

async function verifyOtp() {
  error.value = "";
  fields.value = {};
  loading.value = true;
  try {
    await api.post("/api/v1/auth/password/forgot/verify", {
      email: sentTo.value,
      otp: form.otp.trim(),
    });
    step.value = 3;
  } catch (e) {
    fail(e);
  } finally {
    loading.value = false;
  }
}

async function submit() {
  error.value = "";
  fields.value = {};
  if (form.password.length < 8) {
    fields.value = { new_password: "Kata sandi baru minimal 8 karakter." };
    return;
  }
  if (form.password !== form.confirm) {
    fields.value = { confirm: "Konfirmasi kata sandi tidak sama." };
    return;
  }
  loading.value = true;
  try {
    await auth.resetPassword({
      email: sentTo.value,
      otp: form.otp.trim(),
      new_password: form.password,
    });
    router.push(
      auth.store && !auth.store.onboarding_done
        ? { name: "onboarding" }
        : { name: "dashboard" },
    );
  } catch (e) {
    fail(e);
  } finally {
    loading.value = false;
  }
}

function back() {
  step.value = step.value === 3 ? 2 : 1;
  error.value = "";
  fields.value = {};
}
</script>

<template>
  <AuthLayout>
    <button
      v-if="step > 1"
      class="btn btn-ghost btn-sm back"
      type="button"
      :disabled="loading"
      @click="back"
    >
      <ArrowLeft :size="16" /> {{ step === 2 ? "Ubah email" : "Kembali" }}
    </button>

    <template v-if="step === 1">
      <h1>Lupa kata sandi?</h1>
      <p class="muted sub">
        Masukkan email akunmu. Kami kirim kode 6 digit untuk memastikan itu
        benar-benar kamu.
      </p>
      <form class="stack" novalidate @submit.prevent="sendOtp">
        <div class="field">
          <label for="email">Email</label>
          <input
            id="email"
            v-model="form.email"
            class="input"
            :class="{ invalid: fields.email }"
            type="email"
            inputmode="email"
            autocomplete="email"
            placeholder="nama@usaha.id"
            autofocus
          />
          <span v-if="fields.email" class="err">{{ fields.email }}</span>
        </div>
        <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
        <button class="btn btn-primary btn-block" :disabled="loading">
          <Mail :size="18" />
          {{ loading ? "Mengirim kode…" : "Kirim kode OTP" }}
        </button>
      </form>
    </template>

    <template v-else-if="step === 2">
      <h1>Cek email Anda</h1>
      <p class="muted sub">
        Kode 6 digit sudah dikirim ke <b>{{ sentTo }}</b
        >. Cek juga folder Spam/Promosi bila belum masuk.
      </p>
      <form class="stack" novalidate @submit.prevent="verifyOtp">
        <div class="field">
          <label for="otp">Kode OTP</label>
          <input
            id="otp"
            v-model="form.otp"
            class="input otp"
            :class="{ invalid: fields.otp }"
            inputmode="numeric"
            autocomplete="one-time-code"
            maxlength="6"
            placeholder="••••••"
            autofocus
            @input="form.otp = form.otp.replace(/\D/g, '')"
          />
          <span v-if="fields.otp" class="err">{{ fields.otp }}</span>
          <span v-else class="hint">Kode berlaku 10 menit.</span>
        </div>
        <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
        <button
          class="btn btn-primary btn-block"
          :disabled="loading || form.otp.length !== 6"
        >
          <ShieldCheck :size="18" />
          {{ loading ? "Memeriksa…" : "Verifikasi kode" }}
        </button>
      </form>
      <p class="alt">
        Tidak menerima kode?
        <button
          class="link"
          type="button"
          :disabled="cooldown > 0 || loading"
          @click="sendOtp"
        >
          {{ cooldown > 0 ? `Kirim ulang (${cooldown} dtk)` : "Kirim ulang" }}
        </button>
      </p>
    </template>

    <template v-else>
      <h1>Buat kata sandi baru</h1>
      <p class="muted sub">
        Kode terverifikasi. Setelah disimpan, semua perangkat lain akan
        dikeluarkan dari akun <b>{{ sentTo }}</b>.
      </p>
      <form class="stack" novalidate @submit.prevent="submit">
        <div class="field">
          <label for="pw">Kata sandi baru</label>
          <PasswordInput
            id="pw"
            v-model="form.password"
            :invalid="!!fields.new_password"
            autocomplete="new-password"
          />
          <span v-if="fields.new_password" class="err">{{
            fields.new_password
          }}</span>
          <span v-else class="hint">Minimal 8 karakter.</span>
        </div>
        <div class="field">
          <label for="pw2">Ulangi kata sandi baru</label>
          <PasswordInput
            id="pw2"
            v-model="form.confirm"
            :invalid="!!fields.confirm"
            autocomplete="new-password"
          />
          <span v-if="fields.confirm" class="err">{{ fields.confirm }}</span>
        </div>
        <div v-if="error" class="alert danger" role="alert">{{ error }}</div>
        <button class="btn btn-primary btn-block" :disabled="loading">
          <KeyRound :size="18" />
          {{ loading ? "Menyimpan…" : "Simpan & masuk" }}
        </button>
      </form>
    </template>

    <p class="alt">
      Ingat kata sandimu? <RouterLink to="/masuk">Masuk</RouterLink>
    </p>
  </AuthLayout>
</template>

<style scoped>
.sub {
  margin: 6px 0 20px;
}
.alt {
  margin-top: 20px;
  text-align: center;
  font-size: 0.9rem;
  color: var(--muted);
}
.back {
  margin: 0 0 14px -8px;
}
.otp {
  font-size: 1.6rem;
  font-weight: 800;
  letter-spacing: 0.6em;
  text-align: center;
}
.link {
  border: 0;
  background: none;
  padding: 0;
  font: inherit;
  font-weight: 700;
  color: var(--brand);
  cursor: pointer;
}
.link:disabled {
  color: var(--muted);
  cursor: default;
}
</style>
