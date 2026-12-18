import { defineConfig } from 'vite';

// Rutas relativas: el sitio funciona en cualquier ruta de GitHub Pages
// (por ejemplo usuario.github.io/revelado/) sin configurar el nombre del repo.
export default defineConfig({
  base: './',
  build: { target: 'es2022' },
});
