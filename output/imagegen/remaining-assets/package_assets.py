"""Create text indexes and AtlasTexture resources; never modify generated pixels."""
import html
import json
from pathlib import Path

BASE = Path(__file__).resolve().parent
PROJECT = BASE.parents[2]
manifest = json.loads((BASE / 'manifest.json').read_text())
inspection = {a['id']: a for a in json.loads((BASE / 'inspection.json').read_text())}
chapters = {a['title']: a['id'] for a in json.loads((PROJECT / 'data/chronicle.json').read_text())}
index = []
for a in manifest['assets']:
    stats = inspection[a['id']]
    entry = {
        'id': a['id'], 'kind': a['kind'], 'file': a['id'] + '.png',
        'width': stats['width'], 'height': stats['height'],
        'transparent_fraction': stats['transparent_fraction'],
    }
    if a.get('title') in chapters:
        entry['chapter_id'] = chapters[a['title']]
    if a['kind'] == 'sheet':
        entry['columns'] = a['columns']
        entry['rows'] = a['rows']
        entry['sprites'] = []
        dest = BASE / 'atlas' / a['id']
        dest.mkdir(parents=True, exist_ok=True)
        for region in stats['regions']:
            # Preserve fixed alignment for overlays and switch states.
            fixed = a['id'] in ('enchantment-overlays', 'ui-endless-and-pips')
            rect = region['rect'] if fixed else region['content_rect']
            x, y, w, h = rect
            if not fixed:
                cell_x, cell_y, cell_w, cell_h = region['rect']
                x0, y0 = max(cell_x, x-3), max(cell_y, y-3)
                x1, y1 = min(cell_x+cell_w, x+w+3), min(cell_y+cell_h, y+h+3)
                x, y, w, h = x0, y0, x1-x0, y1-y0
            resource = dest / (region['id'] + '.tres')
            source = 'res://' + str((BASE / entry['file']).relative_to(PROJECT))
            text = ('[gd_resource type="AtlasTexture" load_steps=2 format=3]\n\n'
                    f'[ext_resource type="Texture2D" path="{source}" id="1"]\n\n'
                    '[resource]\natlas = ExtResource("1")\n'
                    f'region = Rect2({x}, {y}, {w}, {h})\nfilter_clip = true\n')
            if not fixed and not a['id'].startswith('chapter-cards'):
                side = max(w, h) + 8
                text += f'margin = Rect2({(side-w)//2}, {(side-h)//2}, {side-w}, {side-h})\n'
            resource.write_text(text)
            entry['sprites'].append({**region, 'atlas_region': [x,y,w,h],
                                     'resource': str(resource.relative_to(BASE))})
    index.append(entry)
(BASE / 'asset-index.json').write_text(json.dumps(index, indent=2) + '\n')

style = '''body{background:#100c20;color:#e4ddf1;font:16px system-ui;margin:32px auto;max-width:1200px;padding:0 24px}a{color:#c7a5ff}article{margin:36px 0;padding:20px;background:#211733;border:1px solid #57426e;border-radius:8px}img{display:block;width:100%;height:auto;background:repeating-conic-gradient(#302a3c 0% 25%,#433a50 0% 50%) 0/24px 24px}code{color:#d7bdff}.ids{line-height:1.7;color:#bbb0ce}'''
parts = ['<!doctype html><html><head><meta charset="utf-8"><title>Remaining Game Assets</title><style>'+style+'</style></head><body>',
         '<h1>Remaining Game Assets</h1><p>190 assets across 31 PNG files: 19 backgrounds and 171 atlas sprites. Generated with the built-in image generation tool.</p>',
         '<p><a href="asset-index.json">Slice index</a> · <a href="manifest.json">Prompts and provenance</a> · <a href="README.md">Usage notes</a></p>']
for a in index:
    parts.append(f'<article><h2>{html.escape(a["id"])}</h2><p>{a["width"]} × {a["height"]} · <a href="{a["file"]}">PNG</a></p><img loading="lazy" src="{a["file"]}" alt="{html.escape(a["id"])}">')
    if a.get('sprites'):
        parts.append('<p class="ids">Reading order: '+', '.join(f'<a href="{s["resource"]}">{html.escape(s["id"])}</a>' for s in a['sprites'])+'</p>')
    parts.append('</article>')
parts.append('</body></html>')
(BASE / 'index.html').write_text('\n'.join(parts))
print(f'Packaged {len(index)} PNG files and {sum(len(a.get("sprites", [])) for a in index)} AtlasTexture resources.')
