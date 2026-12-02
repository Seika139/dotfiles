import sys
from PIL import Image, ImageDraw
out = sys.argv[1]
S = 1024
def base():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((40, 100, 984, 924), radius=110, fill="#37474f")      # ブラウザ枠 + タイトルバー
    d.rectangle((90, 300, 934, 874), fill="white")                             # ページ領域
    d.rounded_rectangle((200, 420, 824, 790), radius=40, fill="#ff9800")      # 広告
    return im
def slashed():
    im = base(); d = ImageDraw.Draw(im)
    a, b = (130, 130), (894, 894)
    d.line((a, b), fill="white", width=230); d.line((a, b), fill="#d32f2f", width=150)
    return im
for name, im in (("icon", base()), ("hidden", slashed())):
    for n in (16, 32, 48, 128):
        im.resize((n, n), Image.LANCZOS).save(f"{out}/{name}-{n}.png")
