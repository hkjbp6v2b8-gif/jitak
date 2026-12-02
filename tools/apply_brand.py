"""يطبّق هوية جيتك أثناء البناء فقط (ملفاتك في المستودع لا تتغير):
 1) Colors.teal / Colors.tealAccent  ->  ألوان الشعار الزرقاء (lib/brand.dart)
 2) كتابة الاسم: جِيتك  ->  جيتك
 3) خريطة هادئة الألوان (نفس خريطة OpenStreetMap مع فلتر ناعم)"""
import re
from pathlib import Path

IMPORT = "import 'package:jitak/brand.dart';"
OSM_URL = "'https://tile.openstreetmap.org/{z}/{x}/{y}.png'"
TILE_LINE = "urlTemplate: " + OSM_URL + ","
changed = 0

for f in sorted(Path('lib').rglob('*.dart')):
    if f.name == 'brand.dart':
        continue

    text = f.read_text(encoding='utf-8')
    new = text.replace('جِيتك', 'جيتك')

    new = new.replace('Colors.tealAccent', 'Brand.accentSoft')
    new = new.replace('Colors.teal', 'Brand.blue')

    # الخريطة: نفس الرابط من Brand + فلتر ألوان ناعم
    new = new.replace(TILE_LINE, 'urlTemplate: Brand.tileUrl,\n          tileBuilder: Brand.softTile,')
    new = new.replace(OSM_URL, 'Brand.tileUrl')

    if 'Brand.' in new and IMPORT not in new:
        m = re.search(r"^import 'package:flutter/material\.dart';[ \t]*$", new, re.M)
        if m:
            new = new[:m.end()] + '\n' + IMPORT + new[m.end():]
        else:
            new = IMPORT + '\n' + new

    if new != text:
        f.write_text(new, encoding='utf-8')
        changed += 1

print('brand applied to', changed, 'files')
