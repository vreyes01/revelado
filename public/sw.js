// Copia de Revelado para abrirlo sin conexión.
//
// - La página siempre se pide primero a la red: después de publicar una versión nueva, la
//   próxima vez que se abre el sitio se ve esa. La copia guardada solo se usa sin conexión.
// - Los archivos de /assets/ llevan su versión en el nombre, así que nunca quedan viejos.
// - Solo toca lo que está bajo la carpeta de este sitio y las copias que empiezan con su
//   nombre: en el mismo dominio hay otros sitios con sus propias copias.
const PREFIX = 'revelado-';
const CACHE = `${PREFIX}1`;
const ROOT = new URL('./', self.location.href).href;

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const res = await fetch(ROOT, { cache: 'no-cache' });
    if (!res.ok) throw new Error(`No se pudo leer la página: ${res.status}`);
    const html = await res.clone().text();
    await cache.put(ROOT, res);
    const files = [...html.matchAll(/(?:src|href)="(\.\/[^"]+)"/g)].map((m) => new URL(m[1], ROOT).href);
    await Promise.all(files.map((f) => cache.add(f).catch(() => {})));
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith(PREFIX) && key !== CACHE) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  if (event.data?.type !== 'files') return;
  const files = event.data.files.filter((f) => typeof f === 'string' && f.startsWith(ROOT));
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    for (const f of files) {
      if (!(await cache.match(f))) await cache.add(f).catch(() => {});
    }
    // Archivos de versiones anteriores que esta página ya no usa.
    const keep = new Set(files);
    if (![...keep].some((f) => f.endsWith('.js') && f.includes('/assets/'))) return;
    for (const req of await cache.keys()) {
      if (req.url.startsWith(`${ROOT}assets/`) && !keep.has(req.url)) await cache.delete(req);
    }
  })());
});

self.addEventListener('fetch', (event) => {
  const { request } = event;
  if (request.method !== 'GET' || !request.url.startsWith(ROOT)) return;

  if (request.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      try {
        const res = await fetch(request.url, { cache: 'no-cache' });
        if (res.ok) await cache.put(ROOT, res.clone());
        return res;
      } catch {
        return (await cache.match(ROOT)) ?? Response.error();
      }
    })());
    return;
  }

  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(request);
    const net = async () => {
      const res = await fetch(request);
      if (res.ok && res.status === 200) await cache.put(request, res.clone());
      return res;
    };
    if (hit && request.url.startsWith(`${ROOT}assets/`)) return hit;
    if (hit) {
      event.waitUntil(net().catch(() => {}));
      return hit;
    }
    return net();
  })());
});
