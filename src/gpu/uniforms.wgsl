// Parámetros compartidos por el pase final y los pases auxiliares (VHS, CCD).
struct U {
  a: vec4f,        // xy: píxel de salida del origen del mosaico; zw: tamaño total de salida
  imgRect: vec4f,  // área de la foto dentro de la salida (x, y, ancho, alto)
  b: vec4f,        // xy: píxel de fuente en el (0,0) de la textura src; zw: píxel de fuente del origen de imgRect
  c: vec4f,        // xy: tamaño de la fuente; z: tamaño de píxel en unidades de cuadro; w: semilla
  d: vec4f,        // efecto, intensidad, comparación, exposición (multiplicador)
  e: vec4f,        // temperatura, grano, tamaño de grano, halación
  f: vec4f,        // difusión, viñeta, suavidad, tono (años o virado)
  g: vec4f,        // flash, sangrado de color, tracking, ruido
  date: vec4f,     // año, mes, día, mostrar
  h: vec4f,        // nitidez, calidad JPEG, aberración, química
  k: vec4f,        // fugas de luz, polvo y rayas, borde de película, brillo del fósforo
  m: vec4f,        // VHS: señal compuesta, cinta gastada, generación, texto en pantalla
  n: vec4f,        // tele de tubo: activa, curvatura, líneas de barrido, máscara de fósforo
  o: vec4f,        // orillas (Super 8 y ferrotipo), borde de 8 mm, placa de metal, tintas de la risografía
  q: vec4f,        // semitono: tamaño del punto, color, registro corrido, tinta corrida
  t: vec4f,        // movimiento: segundos, semilla del primer cuadro, animado (0 o 1), libre
}

@group(0) @binding(0) var<uniform> u: U;
