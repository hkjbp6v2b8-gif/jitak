"""يولّد أيقونات الويب من الشعار، ويضبط اسم الصفحة والألوان وشاشة البداية.
يعمل أثناء البناء فقط (بعد flutter create) ولا يغيّر ملفاتك في المستودع."""
import json
import re
import sys
from pathlib import Path

from PIL import Image

LOGO = Path('assets/branding/logo.jpg')
WEB = Path('web')

THEME = '#1546CC'      # لون الشعار الأزرق
NAME = 'جيتك'
FULL_NAME = 'جيتك - Jeytak'
DESCRIPTION = 'جيتك: اطلب مشوارك بسهولة'

SPLASH_STYLE = """
  <style id="jt-splash-style">
    html,body{margin:0;height:100%;background:#0F2264}
    #jt-splash{position:fixed;left:0;top:0;right:0;bottom:0;z-index:2147483647;display:flex;align-items:center;justify-content:center;background:linear-gradient(135deg,#1644E0 0%,#1546CC 45%,#0F2264 100%);transition:opacity .5s ease;pointer-events:none}
    #jt-splash .jt-box{position:relative;width:160px;height:160px}
    #jt-splash .jt-ring{position:absolute;left:0;top:0;width:160px;height:160px;border-radius:50%;border:3px solid rgba(255,255,255,.6);opacity:0;animation:jt-ping 2s ease-out infinite}
    #jt-splash .jt-r2{animation-delay:1s}
    #jt-splash img{position:absolute;left:0;top:0;width:160px;height:160px;border-radius:36px;box-shadow:0 12px 32px rgba(0,0,0,.38);animation:jt-pop .7s cubic-bezier(.2,.9,.3,1.25) both}
    #jt-splash .jt-dots{position:absolute;left:0;right:0;top:200px;text-align:center}
    #jt-splash .jt-dots i{display:inline-block;width:9px;height:9px;margin:0 5px;border-radius:50%;background:#fff;opacity:.35;animation:jt-dot 1.2s ease-in-out infinite}
    #jt-splash .jt-dots i:nth-child(2){animation-delay:.2s}
    #jt-splash .jt-dots i:nth-child(3){animation-delay:.4s}
    @keyframes jt-ping{0%{transform:scale(.95);opacity:.6}100%{transform:scale(2.4);opacity:0}}
    @keyframes jt-pop{0%{transform:scale(.55);opacity:0}100%{transform:scale(1);opacity:1}}
    @keyframes jt-dot{0%,100%{opacity:.3;transform:translateY(0)}50%{opacity:1;transform:translateY(-6px)}}
  </style>
"""

SPLASH_BODY = """
  <div id="jt-splash">
    <div class="jt-box">
      <div class="jt-ring"></div><div class="jt-ring jt-r2"></div>
      <img src="icons/Icon-512.png" alt="">
      <div class="jt-dots"><i></i><i></i><i></i></div>
    </div>
  </div>
  <script>
    (function () {
      var done = false;
      function hide() {
        if (done) return;
        done = true;
        var s = document.getElementById('jt-splash');
        if (!s) return;
        s.style.opacity = '0';
        setTimeout(function () { if (s.parentNode) s.parentNode.removeChild(s); }, 600);
      }
      window.addEventListener('flutter-first-frame', hide);
      setTimeout(hide, 15000);
      var mo = new MutationObserver(function () {
        if (document.querySelector('flt-glass-pane, flutter-view')) {
          setTimeout(hide, 900);
          mo.disconnect();
        }
      });
      mo.observe(document.documentElement, { childList: true, subtree: true });
    })();
  </script>
"""


def ensure_logo():
    """يقبل أي اسم لصورة الشعار داخل assets/branding ويوحّده إلى logo.jpg."""
    if LOGO.exists():
        return True
    folder = LOGO.parent
    if not folder.exists():
        return False
    for f in sorted(folder.iterdir()):
        if f.suffix.lower() in ('.jpg', '.jpeg', '.png', '.webp'):
            try:
                Image.open(f).convert('RGB').save(LOGO, quality=95)
                print('logo normalized from', f.name)
                return True
            except Exception as e:  # noqa
                print('cannot read', f.name, e)
    return False


def pad_edge(img, p):
    """يوسّع الصورة بتكرار حوافها (خلفية الشعار متدرجة وناعمة)."""
    w, h = img.size
    out = Image.new('RGB', (w + 2 * p, h + 2 * p))
    out.paste(img, (p, p))
    out.paste(img.crop((0, 0, w, 1)).resize((w, p)), (p, 0))
    out.paste(img.crop((0, h - 1, w, h)).resize((w, p)), (p, h + p))
    out.paste(img.crop((0, 0, 1, h)).resize((p, h)), (0, p))
    out.paste(img.crop((w - 1, 0, w, h)).resize((p, h)), (w + p, p))
    out.paste(Image.new('RGB', (p, p), img.getpixel((0, 0))), (0, 0))
    out.paste(Image.new('RGB', (p, p), img.getpixel((w - 1, 0))), (w + p, 0))
    out.paste(Image.new('RGB', (p, p), img.getpixel((0, h - 1))), (0, h + p))
    out.paste(Image.new('RGB', (p, p), img.getpixel((w - 1, h - 1))), (w + p, h + p))
    return out


def make_icons():
    im = Image.open(LOGO).convert('RGB')
    s = im.size[0] / 1024.0

    def box(l, t, r, b):
        return tuple(int(round(v * s)) for v in (l, t, r, b))

    # مربع حول علامة الموقع (دون الاسم تحتها)
    base = im.crop(box(242, 115, 782, 655))
    padded = pad_edge(base, int(round(70 * s)))

    icons = WEB / 'icons'
    icons.mkdir(parents=True, exist_ok=True)
    for size in (192, 512):
        img = padded.resize((size, size), Image.LANCZOS)
        img.save(icons / f'Icon-{size}.png')
        img.save(icons / f'Icon-maskable-{size}.png')

    base.resize((64, 64), Image.LANCZOS).save(WEB / 'favicon.png')

    # أيقونة شاشة البداية داخل التطبيق
    padded.resize((512, 512), Image.LANCZOS).save(LOGO.parent / 'icon.png')
    print('icons written')


def patch_manifest():
    path = WEB / 'manifest.json'
    if not path.exists():
        return
    data = json.loads(path.read_text(encoding='utf-8'))
    data['name'] = FULL_NAME
    data['short_name'] = NAME
    data['description'] = DESCRIPTION
    data['background_color'] = THEME
    data['theme_color'] = THEME
    data['lang'] = 'ar'
    data['dir'] = 'rtl'
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
    print('manifest patched')


def patch_index():
    path = WEB / 'index.html'
    if not path.exists():
        return
    html = path.read_text(encoding='utf-8')

    html = re.sub(r'<title>.*?</title>', f'<title>{NAME}</title>', html, flags=re.S)
    html = re.sub(
        r'(<meta\s+name="apple-mobile-web-app-title"\s+content=")[^"]*(")',
        rf'\g<1>{NAME}\g<2>', html)
    html = re.sub(
        r'(<meta\s+name="description"\s+content=")[^"]*(")',
        rf'\g<1>{DESCRIPTION}\g<2>', html)

    if 'id="jt-splash"' not in html:
        html = html.replace('</head>', SPLASH_STYLE + '</head>', 1)
        html = re.sub(r'(<body[^>]*>)', lambda m: m.group(1) + SPLASH_BODY, html, count=1)

    if 'name="theme-color"' not in html:
        html = html.replace(
            '</head>', f'  <meta name="theme-color" content="{THEME}">\n</head>', 1)

    path.write_text(html, encoding='utf-8')
    print('index.html patched')


def main():
    if not ensure_logo():
        print('logo not found in assets/branding - skipping icons')
        return 0
    if not WEB.exists():
        print('web folder not found - skipping')
        return 0
    make_icons()
    patch_manifest()
    patch_index()
    return 0


if __name__ == '__main__':
    sys.exit(main())
