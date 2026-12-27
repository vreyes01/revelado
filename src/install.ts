/** Instalación como aplicación: botón, instrucciones según el navegador y copia sin conexión. */

interface InstallEvent extends Event {
  prompt(): Promise<void>;
  userChoice: Promise<{ outcome: 'accepted' | 'dismissed' }>;
}

const installed = () => matchMedia('(display-mode: standalone)').matches
  || (navigator as Navigator & { standalone?: boolean }).standalone === true;

/** Pasos para instalar en los navegadores que no ofrecen hacerlo con un botón. */
function steps(): string {
  const ua = navigator.userAgent;
  const ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  if (ios) {
    return `<p>En iPhone y iPad se instala desde el menú de compartir:</p>
      <ol><li>Toca <b>Compartir</b> en la barra del navegador.</li><li>Elige <b>Agregar a inicio</b>.</li><li>Toca <b>Agregar</b>.</li></ol>`;
  }
  if (/Android/.test(ua)) {
    return `<p>Tu navegador lo instala desde su menú:</p>
      <ol><li>Abre el menú del navegador.</li><li>Elige <b>Instalar aplicación</b> o <b>Agregar a pantalla de inicio</b>.</li></ol>`;
  }
  if (/Macintosh/.test(ua) && /Safari/.test(ua) && !/Chrome|Chromium|Edg|OPR/.test(ua)) {
    return '<p>En Safari, abre el menú <b>Archivo</b> y elige <b>Agregar al Dock</b>.</p>';
  }
  return `<p>Si ves un ícono de instalar en la barra de direcciones, úsalo. Si no aparece, este navegador no instala sitios y puedes hacerlo así:</p>
    <ol><li>Copia la dirección y ábrela en Chrome o Edge.</li><li>Toca <b>Instalar</b> ahí mismo.</li></ol>
    <p>La aplicación queda con su propio ícono y ventana. Aquí puedes seguir usando el sitio igual que siempre.</p>`;
}

export function setupInstall(say: (text: string) => void) {
  const btn = document.getElementById('install') as HTMLButtonElement;
  const help = document.getElementById('installHelp') as HTMLDialogElement;
  let offer: InstallEvent | null = null;

  btn.hidden = installed();
  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault();
    offer = e as InstallEvent;
    btn.hidden = false;
  });
  window.addEventListener('appinstalled', () => {
    offer = null;
    btn.hidden = true;
    say('Revelado quedó instalado.');
  });
  btn.addEventListener('click', async () => {
    if (offer) {
      const o = offer;
      offer = null; // el navegador solo deja usar cada oferta una vez
      await o.prompt();
      return;
    }
    document.getElementById('installBody')!.innerHTML = steps();
    help.showModal();
  });
  document.getElementById('closeInstall')!.addEventListener('click', () => help.close());
  document.getElementById('copyUrl')!.addEventListener('click', async (e) => {
    const b = e.currentTarget as HTMLButtonElement;
    const url = location.origin + location.pathname;
    try {
      await navigator.clipboard.writeText(url);
      b.textContent = 'Dirección copiada';
    } catch {
      b.textContent = url;
    }
  });

  if ('serviceWorker' in navigator && import.meta.env.PROD) {
    navigator.serviceWorker.register('./sw.js', { scope: './' }).then(async () => {
      const reg = await navigator.serviceWorker.ready;
      // Guarda lo que esta versión usó, para abrir sin conexión, y suelta lo de versiones anteriores.
      const send = () => {
        const files = performance.getEntriesByType('resource').map((r) => r.name)
          .filter((u) => u.startsWith(new URL('./', location.href).href));
        reg.active?.postMessage({ type: 'files', files });
      };
      setTimeout(send, 4000);
    }).catch((e) => console.warn('Sin copia para usar sin conexión:', e));
  }
}
