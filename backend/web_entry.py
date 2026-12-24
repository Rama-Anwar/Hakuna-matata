"""Serve a fresh Flutter login shell even when an earlier PWA is cached."""
import hashlib
import re
from pathlib import Path
from fastapi.responses import HTMLResponse, Response
from fastapi.staticfiles import StaticFiles

NO_CACHE = {"Cache-Control": "no-store, max-age=0", "Pragma": "no-cache"}

# Older Flutter workers cached the demo dashboard. Retire only Masar's
# old Flutter worker and its three known caches, not other site data.
RETIRE_WORKER = """
self.addEventListener('install', e => e.waitUntil(self.skipWaiting()));
self.addEventListener('activate', e => e.waitUntil((async () => {
  await Promise.all(['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest'].map(name => caches.delete(name)));
  await self.registration.unregister();
  await self.clients.claim();
})()));
"""
CLEANUP_SCRIPT = """<script>
(async () => {
  if ('serviceWorker' in navigator) {
    try {
      const regs = await navigator.serviceWorker.getRegistrations();
      await Promise.all(regs.filter(r => [r.active, r.waiting, r.installing].some(w =>
        w && new URL(w.scriptURL).pathname === '/flutter_service_worker.js'
      )).map(r => r.unregister()));
    } catch (e) { console.warn('Masar service worker cleanup:', e); }
  }
  if ('caches' in window) {
    try {
      await Promise.all(['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest'].map(name => caches.delete(name)));
    } catch (e) { console.warn('Masar cache cleanup:', e); }
  }
})();
</script>"""

class FreshStaticFiles(StaticFiles):
    async def get_response(self, path, scope):
        response = await super().get_response(path, scope)
        response.headers.update(NO_CACHE)
        return response

def mount_website(app, directory: Path):
    def build_id():
        return hashlib.sha256((directory / 'main.dart.js').read_bytes()).hexdigest()[:16]

    @app.get('/api/build', include_in_schema=False)
    def build_info():
        return Response(content=build_id(), media_type='text/plain', headers=NO_CACHE)

    @app.get('/', include_in_schema=False)
    @app.get('/index.html', include_in_schema=False)
    @app.get('/masar-start', include_in_schema=False)
    def entry():
        html = (directory / 'index.html').read_text(encoding='utf-8')
        revision = build_id()
        # A non-?v= query bypasses the legacy Flutter service worker's cache.
        html = html.replace('src="flutter_bootstrap.js"', f'src="/flutter_bootstrap.js?masar_build={revision}"')
        html = html.replace('</head>', CLEANUP_SCRIPT + '\n</head>')
        return HTMLResponse(html, headers=NO_CACHE)

    @app.get('/flutter_bootstrap.js', include_in_schema=False)
    def bootstrap():
        js = (directory / 'flutter_bootstrap.js').read_text(encoding='utf-8')
        js = js.replace('"mainJsPath":"main.dart.js"', f'"mainJsPath":"/main.dart.js?masar_build={build_id()}"')
        js = re.sub(
            r'_flutter\.loader\.load\(\s*\{\s*serviceWorkerSettings:\s*\{\s*serviceWorkerVersion:\s*"[^"]+"\s*\}\s*\}\s*\);',
            '_flutter.loader.load();', js
        )
        return Response(js, media_type='application/javascript', headers=NO_CACHE)

    @app.get('/flutter_service_worker.js', include_in_schema=False)
    def retired_worker():
        return Response(RETIRE_WORKER, media_type='application/javascript', headers=NO_CACHE)

    app.mount('/', FreshStaticFiles(directory=directory, html=True), name='website')
