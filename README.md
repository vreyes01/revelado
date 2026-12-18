# Revelado

Efectos de imagen retro realistas que corren en el navegador con la tarjeta gráfica (WebGPU).
Las fotos se procesan en el equipo de quien usa el sitio: nunca se suben a ningún servidor.

> Nombre de trabajo. Estado: **fase 0, prueba técnica** con un solo efecto.

## Qué hace hoy

- Abre una foto (JPEG, PNG, WebP; HEIC solo en Safari) respetando la orientación EXIF.
- Aplica **Retrato 400**, un negativo color de sensibilidad 400 simulado por etapas físicas:
  exposición y balance, viñeta de lente, halación (halo rojo-naranja alrededor de luces fuertes),
  difusión, curva característica por canal, escaneo y grano por capa de color.
- Muestra una vista previa en vivo, comparación antes/después y una lupa al 100 % (clic en la foto).
- Exporta a **resolución completa** en JPEG, PNG o WebP, procesando por mosaicos de 2048 px.

## Cómo está hecho

- TypeScript + Vite, sin frameworks.
- Shaders WGSL en `src/gpu/`: `common.wgsl` (color y ruido), `glow.wgsl` (mapas de halación y difusión),
  `film.wgsl` (la emulsión).
- Todo se procesa en luz lineal y con parámetros relativos al tamaño del cuadro, así la vista previa,
  la lupa y la exportación dan el mismo resultado. Los mosaicos no dejan costuras: el resultado es
  idéntico con cualquier tamaño de mosaico.

## Desarrollo

```bash
npm install
npm run dev      # servidor local
npm run build    # compila a dist/
```

Requiere un navegador con WebGPU: Chrome o Edge actualizados, Safari 26 o Firefox en Windows.

## Publicación

Cada push a `main` compila y publica el sitio en GitHub Pages con el flujo
`.github/workflows/deploy.yml`. En la configuración del repo, Pages debe usar **GitHub Actions** como origen.
