"""Read-only operator view of banknote catalog suggestions."""

import base64
import hashlib
import hmac
import os


def enabled():
    return bool(os.getenv('CATALOG_INBOX_TOKEN'))


def suggestions(read_rows, authorization):
    token = os.getenv('CATALOG_INBOX_TOKEN')
    if not token or not hmac.compare_digest(
        authorization.encode('utf-8'), f'Bearer {token}'.encode('utf-8')
    ):
        return None

    fields = ('id', 'metadata', 'sources', 'sightings', 'lastSeen')
    return {'suggestions': [{field: row[field] for field in fields} for row in read_rows()]}


SCRIPT = r"""
const form = document.querySelector('form');
const tokenInput = document.querySelector('#token');
const submit = form.querySelector('button');
const status = document.querySelector('#status');
const results = document.querySelector('#results');

function cell(row, text) {
    const element = row.insertCell();
    element.textContent = text;
    return element;
}

function render(suggestions) {
    for (const suggestion of suggestions) {
        const row = results.insertRow();
        cell(row, suggestion.metadata.verification === 'unverified'
            ? 'Identidad provisional'
            : 'Referencia del emisor');
        for (const key of ['country', 'currency', 'denomination', 'series']) {
            cell(row, suggestion.metadata[key] ?? '');
        }
        cell(row, suggestion.metadata.issuer ?? '');
        cell(row, suggestion.sightings);
        const date = new Date(suggestion.lastSeen);
        cell(row, Number.isNaN(date.valueOf()) ? '' : date.toLocaleString());
        const references = cell(row, '');
        for (const source of suggestion.sources) {
            let url;
            try {
                url = new URL(source.url);
            } catch {
                continue;
            }
            if (url.protocol !== 'https:' || url.username || url.password) continue;
            const link = document.createElement('a');
            link.href = url.href;
            link.textContent = source.title || url.hostname;
            link.target = '_blank';
            link.rel = 'noopener noreferrer';
            references.append(link, document.createElement('br'));
        }
    }
    status.textContent = suggestions.length
        ? 'Sugerencias encontradas: ' + suggestions.length
        : 'Todavía no hay sugerencias.';
}

form.addEventListener('submit', async event => {
    event.preventDefault();
    const token = tokenInput.value.trim();
    if (!token || submit.disabled) return;
    tokenInput.value = '';
    results.replaceChildren();
    status.textContent = 'Cargando…';
    submit.disabled = true;
    try {
        const response = await fetch('/catalog-inbox/suggestions', {
            headers: {Authorization: 'Bearer ' + token},
            cache: 'no-store',
            credentials: 'omit',
            redirect: 'error',
        });
        if (response.status === 401 || response.status === 403) {
            status.textContent = 'El token de operador es inválido.';
            return;
        }
        if (!response.ok) throw new Error();
        const {suggestions} = await response.json();
        render(suggestions);
    } catch {
        results.replaceChildren();
        status.textContent = 'No se pudo cargar el buzón.';
    } finally {
        submit.disabled = false;
    }
});
"""

STYLE = """
body { margin: 2rem auto; padding: 0 1rem; max-width: 75rem; font-family: system-ui, sans-serif; }
h1 { font-size: 1.8rem; }
label { display: block; margin-bottom: .4rem; }
input, button { font: inherit; padding: .5rem; }
section { overflow: auto; }
table { border-collapse: collapse; width: 100%; }
th, td { border-bottom: 1px solid #8887; padding: .7rem; text-align: left; vertical-align: top; }
a { overflow-wrap: anywhere; }
"""


def csp_hash(content):
    return base64.b64encode(hashlib.sha256(content.encode()).digest()).decode()


PAGE_HEADERS = {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
    'Content-Security-Policy': (
        "default-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; "
        f"script-src 'sha256-{csp_hash(SCRIPT)}'; style-src 'sha256-{csp_hash(STYLE)}'; connect-src 'self'"
    ),
}

PAGE_HTML = f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="color-scheme" content="light dark">
  <title>Sugerencias para el catálogo</title>
  <style>{STYLE}</style>
</head>
<body>
  <h1>Sugerencias para el catálogo</h1>
  <form method="post" autocomplete="off">
    <label for="token">Token de operador</label>
    <input id="token" type="password" required autocomplete="off" spellcheck="false">
    <button type="submit">Cargar sugerencias</button>
  </form>
  <p id="status" role="status"></p>
  <section aria-label="Sugerencias">
    <table>
      <thead><tr>
        <th scope="col">Origen de la identidad</th>
        <th scope="col">País</th><th scope="col">Moneda</th><th scope="col">Denominación</th>
        <th scope="col">Serie</th><th scope="col">Emisor</th>
        <th scope="col">Registros</th><th scope="col">Último registro</th>
        <th scope="col">Fuentes oficiales</th>
      </tr></thead>
      <tbody id="results"></tbody>
    </table>
  </section>
  <script>{SCRIPT}</script>
</body>
</html>""".encode()
