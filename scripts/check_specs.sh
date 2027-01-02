#!/usr/bin/env bash
# Consistency check for specification/ and docs/decisions/:
#   - every spec file has a unique `# S<NN> Title` line, a Status and a Release header
#   - every spec file is listed in roadmap.md (file name + matching status) and in dependency-graph.md (node)
#   - every spec file name referenced in roadmap.md / specs exists; dependencies sort before the dependent file
#   - relative markdown links in specification/*.md and docs/decisions/*.md resolve
#   - no leftover "OWNER DECISION" text in specs
# Exit code 1 when anything is reported.
set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null || dirname "$0"/..)" || exit 2
exec python3 - <<'PY'
import glob, os, re, sys

errors = []
err = errors.append
spec_files = sorted(glob.glob('specification/20[0-9][0-9]-*.md'))
roadmap = open('specification/roadmap.md').read()
graph = open('specification/dependency-graph.md').read()
ids = {}
for f in spec_files:
    name = os.path.basename(f)
    t = open(f).read()
    if not re.match(r'^20\d\d-\d\d-\d\d_\d{4}[a-z]?-[a-z0-9-]+\.md$', name):
        err(f'{name}: bad file name pattern')
    m = re.match(r'# (S\d+) (.+)', t)
    st = re.search(r'\*\*Status:\*\* (.+?) \| \*\*Release:\*\* (.+?) \| \*\*ID:\*\* (S\d+)', t)
    if not m or not st:
        err(f'{name}: missing "# S<NN> Title" or Status/Release/ID header'); continue
    sid = m.group(1)
    if st.group(3) != sid:
        err(f'{name}: header ID {st.group(3)} differs from title {sid}')
    if sid in ids:
        err(f'{name}: duplicate id {sid} (also {ids[sid]})')
    ids[sid] = name
    status = st.group(1).split(' ')[0].split('(')[0]
    if f'`{name}`' not in roadmap:
        err(f'{name}: not listed in roadmap.md')
    else:
        row = next((l for l in roadmap.split('\n') if f'`{name}`' in l and re.match(r'^\| S\d+ \|', l)), '')
        if row and not re.search(r'\| ' + re.escape(status) + r' \|', row):
            err(f'{name}: status "{status}" differs from the roadmap row: {row[:90]}')
    if not re.search(r'^\s+' + sid + r'\["', graph, re.M):
        err(f'{name}: {sid} has no node in dependency-graph.md')
    if 'OWNER DECISION' in t:
        err(f'{name}: leftover "OWNER DECISION" text')
    dl = re.search(r'\*\*Depends on:\*\* (.+)', t)
    for d in re.findall(r'`(20\d\d-[^`]+\.md)`', dl.group(1) if dl else ''):
        if not os.path.exists('specification/' + d):
            err(f'{name}: depends on missing file {d}')
        elif d >= name:
            err(f'{name}: dependency {d} does not sort before it')
        did = next((k for k, v in ids.items() if v == d), None)
    # graph edges must match the Depends header
for f in spec_files:
    t = open(f).read()
    m = re.match(r'# (S\d+) ', t)
    if not m: continue
    sid = m.group(1)
    dl = re.search(r'\*\*Depends on:\*\* (.+)', t)
    deps = []
    for d in re.findall(r'`(20\d\d-[^`]+\.md)`', dl.group(1) if dl else ''):
        dm = re.match(r'# (S\d+) ', open('specification/' + d).read()) if os.path.exists('specification/' + d) else None
        if dm: deps.append(dm.group(1))
    for d in deps:
        if not re.search(r'^\s+' + d + r' --> ' + sid + r'$', graph, re.M):
            err(f'{os.path.basename(f)}: edge {d} --> {sid} missing in dependency-graph.md')

for name in set(re.findall(r'`(20\d\d-[^`]+\.md)`', roadmap)):
    if not os.path.exists('specification/' + name):
        err(f'roadmap.md: references missing file {name}')

link = re.compile(r'\]\(([^)#\s]+)(?:#[^)]*)?\)')
for f in glob.glob('specification/*.md') + glob.glob('docs/decisions/*.md'):
    base = os.path.dirname(f)
    for target in link.findall(open(f).read()):
        if re.match(r'^[a-z]+:', target):
            continue
        if not os.path.exists(os.path.normpath(os.path.join(base, target))):
            err(f'{f}: broken link {target}')

if errors:
    print('\n'.join(errors))
    print(f'check_specs: {len(errors)} problem(s)')
    sys.exit(1)
print(f'check_specs: OK ({len(spec_files)} specs, {len(ids)} ids)')
PY
