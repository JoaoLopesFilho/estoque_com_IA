import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

export default defineConfig({
  plugins: [react()],
  server: {
    // Em desenvolvimento, /api vai para o backend. A chave do LLM fica só lá.
    proxy: { '/api': 'http://localhost:3000' },
  },
});
