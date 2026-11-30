"""يطبّق هوية جيتك أثناء البناء فقط (ملفاتك في المستودع لا تتغير):
 1) Colors.teal / Colors.tealAccent  ->  ألوان الشعار الزرقاء (lib/brand.dart)
 2) كتابة الاسم: جِيتك  ->  جيتك"""
import re
from pathlib import Path

IMPORT = "import 'package:jitak/brand.dart';"
changed = 0

for f in sorted(Path('lib').rglob('*.dart')):
    if f.name == 'brand.dart':
        continue

    text = f.read_text(encoding='utf-8')
    new = text.replace('جِيتك', 'جيتك')

    if 'Colors.teal' in new:
        new = new.replace('Colors.tealAccent', 'Brand.accentSoft')
        new = new.replace('Colors.teal', 'Brand.blue')
        if IMPORT not in new:
            m = re.search(r"^import 'package:flutter/material\.dart';[ \t]*$", new, re.M)
            if m:
                new = new[:m.end()] + '\n' + IMPORT + new[m.end():]
            else:
                new = IMPORT + '\n' + new

    if new != text:
        f.write_text(new, encoding='utf-8')
        changed += 1

print('brand applied to', changed, 'files')
