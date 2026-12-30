"""Builds index.html, one file with everything inside, from template.html, logo-symbols.svg and img/."""
import base64
from pathlib import Path

here = Path(__file__).parent
uri = lambda p: "data:image/webp;base64," + base64.b64encode(p.read_bytes()).decode()
rules = {"strip-": ".pan.{}", "map-": ".map-{}"}
css, page = [], (here / "template.html").read_text(encoding="utf-8")
for p in sorted((here / "img").glob("*.webp")):
    if f"IMG_{p.stem}" in page:
        page = page.replace(f"IMG_{p.stem}", uri(p))
        continue
    sel = next((r.format(p.stem[len(k):]) for k, r in rules.items() if p.stem.startswith(k)), f".im-{p.stem}")
    css.append(f"{sel}{{background-image:url({uri(p)})}}")
page = page.replace("/*IMAGES*/", "\n".join(css)).replace("<!--LOGO-->", (here / "logo-symbols.svg").read_text())
(here / "index.html").write_text(page, encoding="utf-8")
print(len(page) // 1024, "KB")
