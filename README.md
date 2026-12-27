# Revelado

Efectos de imagen retro realistas que corren en el navegador con la tarjeta gráfica (WebGPU).
Las fotos se procesan en el equipo de quien usa el sitio: nunca se suben a ningún servidor.

> Nombre de trabajo. Hoy tiene 24 efectos.

## Qué hace hoy

- Abre una foto (JPEG, PNG, WebP; HEIC solo en Safari) respetando la orientación EXIF.
- 24 efectos, cada uno simulado por etapas físicas y con sus propios ajustes:
  - **Retrato 400:** negativo color suave, halación roja en luces fuertes, grano por capa de color.
  - **Diario 200:** negativo de consumo con colores vivos y sombras algo verdes.
  - **Cine 500T:** negativo de cine para tungsteno, sombras azul verdosas y halación roja intensa.
  - **Diapositiva 100:** positivo de alto contraste, negros profundos y color saturado.
  - **Revelado cruzado:** contraste fuerte, amarillos y verdes intensos, sombras azules.
  - **Super 8:** película casera de 8 mm proyectada: color intenso, negros profundos, grano grueso, lente
    blando, luz despareja, orillas de la ventanilla del proyector con un pelo, y borde opcional de 8 mm con
    su perforación.
  - **Lomo:** cámara de juguete con viñeta muy marcada, color saturado y fugas de luz.
  - **Plata 400:** blanco y negro pancromático con grano de plata y virado sepia opcional.
  - **Ferrotipo:** placa de colodión húmedo sobre hierro del siglo XIX: sensible solo al azul (cielos blancos,
    piel y rojos oscuros), tonos café y plata, lente antiguo borroso en remolino hacia las orillas, capa dispareja
    con orilla irregular, barniz amarillo y óxido, y borde opcional de placa de metal.
  - **Semitono:** impresión de diario o revista con trama de puntos en cuatro tintas a 15°, 75°, 0° y 45°, o solo
    en negro; coberturas calculadas para que la mezcla de puntos conserve los tonos de la foto, planchas
    corridas, tinta que se esparce y papel de diario que amarillea. En miniaturas pasa a tono continuo para
    evitar moiré.
  - **Risografía:** impresión de afiche o fanzine en dos o tres tintas planas semitransparentes (rosa y azul,
    rojo y verde azulado, amarillo y azul, tres tintas, o negro y rojo). La foto se separa en esas tintas
    buscando el color más parecido; grano de tinta, manchas, bandas del rodillo, puntos sin tinta y registro corrido.
  - **Foto impresa:** copia en papel de los años 70 u 80, desteñida hacia el rojo, con textura de papel y
    margen blanco que amarillea y se gasta en las orillas.
  - **Instantánea:** recorte cuadrado con marco de papel, química suave, revelado disparejo y años.
  - **VHS:** imagen a 480 líneas, color con poco ancho de banda y corrido, realce de bordes, ruido de cinta,
    falla de tracking, señal compuesta (arcoíris en detalles finos), cinta gastada (imagen doblada arriba,
    pérdidas, color que se va), copia de copia, estela de las luces, texto de reproducción o de grabación
    con hora y fecha, recorte 4:3 y opción de verlo en una tele de tubo.
  - **Tele de tubo:** la imagen en un televisor: pantalla curva con esquinas redondeadas, líneas del barrido
    con haz más grueso en las luces, rejilla de fósforo rojo, verde y azul, y brillo del vidrio.
  - **Desechable:** flash frontal, lente de plástico blando en las esquinas, aberración cromática,
    película de consumo y fecha naranja impresa en la película.
  - **CCD 2000:** compacta digital de unos 3 MP con ruido de color, nitidez exagerada, borde morado en luces
    quemadas y compresión JPEG real (DCT 8 x 8 y color 4:2:0).
  - **Placa de color 1907:** placa de vidrio con mosaico de granos de almidón naranjos, verdes y violetas; imagen
    suave y oscura, con manchas en las orillas y máscara de papel negro opcional.
  - **Cámara de cajón 1950:** blanco y negro cálido con lente de una sola pieza, nítido solo al centro, y copia
    de orilla dentada sobre una hoja negra de álbum.
  - **Juguete 6×6:** foto cuadrada de cámara de plástico: pálida, sombras azules, esquinas que se pierden en
    negro y doble exposición opcional.
  - **Ojo de pez:** imagen redonda inflada al centro, con el tubo del lente alrededor.
  - **Consola 1998:** cámara de consola portátil: 128 × 112 píxeles, cuatro tonos con trama ordenada y cinco paletas.
  - **Visión nocturna:** cámara de video de los 90 en modo infrarrojo, grabada en cinta.
  - **Escena de cine:** recorte 1,85, 2,39 o 2,76, destellos anamórficos azules, sombras verde azuladas con
    piel cálida, halación y franjas negras opcionales.
- En las películas: fugas de luz, polvo y rayas del escaneo (claros en negativos, oscuros en positivos),
  años (el colorante cian se pierde y la base amarillea) y borde de película de 35 mm con perforaciones.
- Hoja de contacto con miniaturas de la propia foto, comparación arrastrando una línea sobre la foto y vista
  al 100 % (clic en la foto).
- Se puede instalar como aplicación y abrir sin conexión (`public/sw.js`, `src/install.ts`).
- Exporta a **resolución completa** en JPEG, PNG o WebP, procesando por mosaicos de 2048 px.

- **En movimiento (VHS y Tele de tubo):** la vista puede animarse (ruido nuevo en cada cuadro, banda de tracking
  que sube, reloj con los dos puntos que parpadean, franja de interferencia en la tele) y se puede exportar un
  video de 4 s a 720 líneas (MP4 o WebM, según lo que grabe el navegador) o un GIF de 2 s a 360 líneas.

## Cómo está hecho

- TypeScript + Vite, sin frameworks.
- Dos motores con los mismos efectos: **WebGPU** (principal, `src/gpu/`) y **WebGL2** como respaldo
  (`src/gl/`) para navegadores que no entregan WebGPU, como Opera GX. Con `?motor=webgl` en la dirección
  se fuerza el respaldo.
- Shaders WGSL en `src/gpu/`: `common.wgsl` (color y ruido), `text.wgsl` (dígitos de siete segmentos),
  `glow.wgsl` (halación, difusión y suavidad), `vhs.wgsl` (cadena de video), `ccd.wgsl` (cámara y JPEG)
  y `final.wgsl` (pase final por píxel). Los efectos y sus ajustes están en `src/effects.ts`.
- El color de las películas se satura por densidad de colorantes (`dyeSat`): los colores fuertes se oscurecen, como
  en la película, en vez de encenderse.
- En WebGL2 el pase final se compila por efecto (`FX_ID`), así el compilador descarta el código de los demás.
- El ojo de pez deforma la foto: su fórmula está en `fishMap` (shaders) y en `fishRegion` (`backend.ts`), y las dos
  tienen que coincidir para que la exportación por mosaicos no deje costuras.
- Todo se procesa en luz lineal y con parámetros relativos al tamaño del cuadro, así la vista previa,
  la lupa y la exportación dan el mismo resultado.
- Lo que necesita vecinos lejanos (halación, cuadro de video, imagen de la cámara) se calcula una vez para la
  imagen entera a baja resolución. Por eso los mosaicos no dejan costuras: el resultado es idéntico con
  cualquier tamaño de mosaico.

## Desarrollo

```bash
npm install
npm run dev      # servidor local
npm run build    # compila a dist/
```

Funciona con WebGPU (Chrome o Edge actualizados, Safari 26, Firefox en Windows) y, si no está, con WebGL2,
que tienen casi todos los navegadores actuales.

## Publicación

Cada push a `main` compila y publica el sitio en GitHub Pages con el flujo
`.github/workflows/deploy.yml`. En la configuración del repo, Pages debe usar **GitHub Actions** como origen.

## Créditos

- Foto de ejemplo: *Chelsea*, de Stéfan van der Walt (CC0), incluida en scikit-image.
- Tipografía: Archivo, de Omnibus-Type (SIL Open Font License, en `src/fuentes/`).
