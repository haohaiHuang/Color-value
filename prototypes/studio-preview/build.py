"""Package the two native Studio workbench pages and their media assets."""
from pathlib import Path
import shutil
import sys

here = Path(__file__).resolve().parent


def replace(path, old, new):
    text = path.read_text()
    if text.count(old) != 1:
        raise ValueError(old[:80])
    path.write_text(text.replace(old, new))


def package(app):
    resources = app / "Contents/Resources"
    photos = here.parent / "photo-prototype"
    for item in [photos / "region.js", *(photos / "photos").glob("*.jpg")]:
        shutil.copy2(item, resources)
    hybrid = (here.parent / "photo-ai/hybrid.js").read_text().split("function status(")[0]
    (resources / "hybrid.js").write_text(hybrid)
    page = resources / "Photo-Workbench.html"
    template = resources / "Studio-Workbench.html"
    shutil.copy2(here.parent / "Studio-Workbench.html", template)
    replace(template, '<p id="guide">拖颜色到画面，或先选对象再点左侧颜色</p>',
            '<p id="guide" role="status"></p>')
    replace(template, '<button id="saveBoard" class="link">保存当前五色</button>', '')
    source = template.read_text()
    start = source.index("function showShelf(){")
    end = source.index("$('#heart').onclick", start)
    source = source[:start] + (here / "shelf.js").read_text() + source[end:]
    start = source.index("$('#saveBoard').onclick")
    end = source.index("const canvas=$('#photo')", start)
    template.write_text(source[:start] + source[end:])
    shutil.copy2(template, page)
    replace(page, "</style>\n<header", (here / "photo.css").read_text() + "</style>\n<header")
    startup = "showRecent();showShelf();openScene(0);loadRef(data.photo,true)"
    replace(page, startup, (here / "photo.js").read_text())
    scripts = ("help.js", "header.js", "workbench-en.js", "extras-en.js", "language.js")
    ui = "\n".join((here / name).read_text() for name in scripts)
    for target in (template, page):
        source = target.read_text()
        a = source.index("function serviceRow(service)")
        b = source.index("const receivers=", a)
        source = source[:a] + (here / "settings.js").read_text() + "\n" + source[b:]
        target.write_text(source)
        replace(target, "</style>\n<header", (here / "help.css").read_text() + (here / "header.css").read_text() + "</style>\n<header")
        replace(target, "function listReceivers(){", "function listReceivers(){\n reviewVersion=serviceVersion")
        replace(target, "native('generate',{engine,image,...config})",
                "native('generate',{engine,image,version:reviewVersion,...config})")
        replace(target, "if(!pending||working)return", "if(!pending||working||expireReview())return")
        replace(target, "key:service.key}:{}", "key:service.key}:{localModel:service.model}")
        replace(target, "const list=enabled()\n if(!list.includes", "if(typeof photoMenu!=='undefined')return\n const list=enabled()\n if(!list.includes")
        replace(target, "filter(s=>s.enabled)\nlet selectedService",
                "filter(s=>s.enabled&&(s.endpoint||available.includes(s.id)))\nlet selectedService")
        replace(target, "未启用重建服务，请将图片导入左栏取色", "如需导入截图，请在设置里添加并启用重建服务")
        replace(target, "'通过本机 '+service.name+' 账户调用模型'",
                "'通过 '+(service.id==='pi'?'Pi':'Codex')+' 调用 '+service.model+'，截图可能发送到模型服务端'")
        replace(target, "</script>\n</html>", "\n" + ui + "\n</script>\n</html>")
    for name in ("guide.html", "video.html", "guide-en.html", "video-en.html", "walkthrough.mp4"):
        shutil.copy2(here / name, resources)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(f"Usage: {sys.argv[0]} /path/to/Studio.app")
    package(Path(sys.argv[1]))
