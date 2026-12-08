#!/usr/bin/env bash
# Diff guard for the static policy pages (S67): web/policies/volleyref{,/pl}/index.html must keep the
# content of the legacy Astro pages (docs/legacy/reference-code/policies-astro/volleyref/).
# Per language it compares:
#   - the h1-h3 headings (text, in order) and the number of <section> elements
#   - the href values of all links, in order
#   - the visible text of <main> as a word sequence (tags and comments removed; markup is not compared)
# Also checks that each page has <html lang>, <title>, a viewport meta, the stylesheet link and no <script>.
# Exit code 1 when anything is reported.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2
exec python3 - <<'PY'
import difflib, os, re, sys

PAIRS = [
    ('docs/legacy/reference-code/policies-astro/volleyref/index.astro', 'web/policies/volleyref/index.html', 'en'),
    ('docs/legacy/reference-code/policies-astro/volleyref/pl.astro', 'web/policies/volleyref/pl/index.html', 'pl'),
]
errors = []


def read(path):
    if not os.path.exists(path):
        errors.append(f'{path}: missing')
        return None
    with open(path, encoding='utf-8') as fh:
        return fh.read()


def main_block(text):
    m = re.search(r'<main\b.*?</main>', text, re.S)
    if not m:
        return None
    return re.sub(r'<!--.*?-->', ' ', m.group(0), flags=re.S)


def words(block):
    return re.sub(r'<[^>]+>', ' ', block).split()


def headings(block):
    return [' '.join(re.sub(r'<[^>]+>', ' ', h).split())
            for h in re.findall(r'<h[1-3]\b[^>]*>(.*?)</h[1-3]>', block, re.S)]


for src_path, html_path, lang in PAIRS:
    src = read(src_path)
    html = read(html_path)
    if src is None or html is None:
        continue
    src_main = main_block(src)
    html_main = main_block(html)
    if src_main is None or html_main is None:
        errors.append(f'{html_path}: no <main> block to compare')
        continue

    src_h, html_h = headings(src_main), headings(html_main)
    if src_h != html_h:
        diff = '\n'.join(difflib.unified_diff(src_h, html_h, 'astro', 'html', lineterm=''))
        errors.append(f'{html_path}: headings differ from {src_path}:\n{diff}')

    src_s, html_s = len(re.findall(r'<section\b', src_main)), len(re.findall(r'<section\b', html_main))
    if src_s != html_s:
        errors.append(f'{html_path}: {html_s} sections, Astro source has {src_s}')

    src_links = re.findall(r'href="([^"]*)"', src_main)
    html_links = re.findall(r'href="([^"]*)"', html_main)
    if src_links != html_links:
        diff = '\n'.join(difflib.unified_diff(src_links, html_links, 'astro', 'html', lineterm=''))
        errors.append(f'{html_path}: links differ from {src_path}:\n{diff}')

    src_w, html_w = words(src_main), words(html_main)
    if src_w != html_w:
        diff = [d for d in difflib.unified_diff(src_w, html_w, 'astro', 'html', lineterm='', n=3)]
        errors.append(f'{html_path}: text differs from {src_path} ({len(diff)} diff lines):\n'
                      + '\n'.join(diff[:60]))

    if not re.search(r'<html\b[^>]*\blang="%s"' % lang, html):
        errors.append(f'{html_path}: <html lang="{lang}"> missing')
    if not re.search(r'<title>[^<]+</title>', html):
        errors.append(f'{html_path}: <title> missing')
    if not re.search(r'<meta\s+name="viewport"', html):
        errors.append(f'{html_path}: viewport meta missing')
    if not re.search(r'<meta\s+charset=', html, re.I):
        errors.append(f'{html_path}: charset meta missing')
    if '<link rel="stylesheet" href="/policies/policy.css">' not in html:
        errors.append(f'{html_path}: stylesheet link to /policies/policy.css missing')
    if re.search(r'<script\b', html, re.I):
        errors.append(f'{html_path}: contains <script> (pages must work without JavaScript)')

if not os.path.exists('web/policies/policy.css'):
    errors.append('web/policies/policy.css: missing')

if errors:
    print('\n\n'.join(errors))
    sys.exit(1)
print(f'policy pages match the Astro source ({len(PAIRS)} pages)')
PY
