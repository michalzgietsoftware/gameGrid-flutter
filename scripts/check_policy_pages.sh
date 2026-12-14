#!/usr/bin/env bash
# Structure guard for the static policy pages (S67, decision 0017): web/policies/volleyref{,/pl}/index.html.
# The HTML is the source of truth for the text (the legacy Astro pages in docs/legacy are history only and
# are NOT compared any more). The script checks:
#   - EN <-> PL parity: same number of <section> elements, same number of h1-h3 headings, same list of href values
#     (except the language-toggle link)
#   - each page has <html lang>, <title>, a viewport meta, a charset meta, the stylesheet link, one h1, no <script>
#   - each page has one <header class="app-header"> (S114) with a link to / and the GameGrid-volley text, and a logo
#     image that exists under web/
# It cannot check that the text is true: every legal text change needs an owner review (decision 0017).
# Exit code 1 when anything is reported.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2
exec python3 - <<'PY'
import os, re, sys

PAGES = [
    ('web/policies/volleyref/index.html', 'en'),
    ('web/policies/volleyref/pl/index.html', 'pl'),
]
errors = []
data = {}


def read(path):
    if not os.path.exists(path):
        errors.append(f'{path}: missing')
        return None
    with open(path, encoding='utf-8') as fh:
        return fh.read()


def main_block(text):
    m = re.search(r'<main\b.*?</main>', text, re.S)
    return re.sub(r'<!--.*?-->', ' ', m.group(0), flags=re.S) if m else None


for path, lang in PAGES:
    html = read(path)
    if html is None:
        continue
    block = main_block(html)
    if block is None:
        errors.append(f'{path}: no <main> block')
        continue
    links = [h for h in re.findall(r'href="([^"]*)"', block) if not h.startswith('/policies/volleyref')]
    data[lang] = {
        'sections': len(re.findall(r'<section\b', block)),
        'h1': len(re.findall(r'<h1\b', block)),
        'h2': len(re.findall(r'<h2\b', block)),
        'h3': len(re.findall(r'<h3\b', block)),
        'links': links,
    }
    if data[lang]['h1'] != 1:
        errors.append(f'{path}: expected exactly one <h1>, found {data[lang]["h1"]}')

    if not re.search(r'<html\b[^>]*\blang="%s"' % lang, html):
        errors.append(f'{path}: <html lang="{lang}"> missing')
    if not re.search(r'<title>[^<]+</title>', html):
        errors.append(f'{path}: <title> missing')
    if not re.search(r'<meta\s+name="viewport"', html):
        errors.append(f'{path}: viewport meta missing')
    if not re.search(r'<meta\s+charset=', html, re.I):
        errors.append(f'{path}: charset meta missing')
    if '<link rel="stylesheet" href="/policies/policy.css">' not in html:
        errors.append(f'{path}: stylesheet link to /policies/policy.css missing')
    if re.search(r'<script\b', html, re.I):
        errors.append(f'{path}: contains <script> (pages must work without JavaScript)')

    # Header bar (S114): one <header class="app-header"> with a link to / and the brand text, and a logo
    # image that exists in web/ (the deployed site root).
    headers = re.findall(r'<header class="app-header">(.*?)</header>', html, re.S)
    if len(headers) != 1:
        errors.append(f'{path}: expected exactly one <header class="app-header">, found {len(headers)}')
    else:
        header = headers[0]
        if not re.search(r'<a\b[^>]*\bhref="/"', header):
            errors.append(f'{path}: header has no link to /')
        if 'GameGrid-volley' not in header:
            errors.append(f'{path}: header has no GameGrid-volley brand text')
        img = re.search(r'<img\b[^>]*\bsrc="([^"]+)"', header)
        if not img:
            errors.append(f'{path}: header has no logo <img>')
        elif not os.path.exists(os.path.join('web', img.group(1).lstrip('/'))):
            errors.append(f'{path}: header logo {img.group(1)} not found under web/')

if 'en' in data and 'pl' in data:
    en, pl = data['en'], data['pl']
    for key in ('sections', 'h2', 'h3'):
        if en[key] != pl[key]:
            errors.append(f'EN/PL parity: {key} differ (EN {en[key]}, PL {pl[key]})')
    if en['links'] != pl['links']:
        errors.append('EN/PL parity: href lists differ\n  EN: %s\n  PL: %s' % (en['links'], pl['links']))

if not os.path.exists('web/policies/policy.css'):
    errors.append('web/policies/policy.css: missing')

if errors:
    print('\n\n'.join(errors))
    sys.exit(1)
print(f'policy pages: structure and EN/PL parity OK ({len(PAGES)} pages). '
      'Text truth is NOT checked: legal text changes need an owner review (decision 0017).')
PY
