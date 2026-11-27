<script setup lang="ts">
import { ref } from 'vue'
import { Eye, EyeOff } from 'lucide-vue-next'

/** Input kata sandi dengan tombol mata untuk menampilkan/menyembunyikan. */
const model = defineModel<string>({ required: true })
defineProps<{ id?: string; invalid?: boolean; autocomplete?: string; placeholder?: string }>()
const show = ref(false)
</script>

<template>
  <div class="pw">
    <input
      :id="id" v-model="model" class="input" :class="{ invalid }" :type="show ? 'text' : 'password'"
      :autocomplete="autocomplete" :placeholder="placeholder"
    />
    <button type="button" class="eye" :aria-label="show ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'" :aria-pressed="show" @click="show = !show">
      <EyeOff v-if="show" :size="18" /><Eye v-else :size="18" />
    </button>
  </div>
</template>

<style scoped>
.pw { position: relative; }
.pw .input { width: 100%; padding-right: 46px; }
.eye { position: absolute; right: 6px; top: 50%; transform: translateY(-50%); width: 36px; height: 36px; display: grid; place-items: center; border: 0; border-radius: 10px; background: transparent; color: var(--muted); cursor: pointer; }
.eye:hover { color: var(--ink); background: var(--surface-2); }
.eye:focus-visible { outline: none; box-shadow: var(--focus); }
</style>
