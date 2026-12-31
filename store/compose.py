#!/usr/bin/env python3
"""ストアのスクショを組む。シミュレーターで撮った本物の画面(1320x2868)を、表紙の色の地にのせて、上に一言を入れる。
使い方: python3 store/compose.py <撮った画像のフォルダ>   → store/screenshots/1.png …(1320x2868、6.9インチ用)
画面は ui-check.yml が ci-shots ブランチに置いたもの。Chrome で画像にする(playwright)。
"""
import asyncio, base64, os, sys
from playwright.async_api import async_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1320, 2868

# (元の画像, 地の色, 一言, 小さい一言)。色は Palette.swift の表紙の色
SHOTS = [
    ("s01_home", "#246145", "記念日ごとに、\n同じ構図で1枚。", "赤ちゃんの月齢、ペット、ふたりの記念日に"),
    ("s02_album", "#7B4C00", "生後1ヶ月、2ヶ月と、\n並んでいく。", "ラベルと日付は自動で入ります"),
    ("s07_crop", "#385A6D", "前回の写真を重ねて、\n構図をそろえる。", "カメラでも、写真アプリから選ぶときも"),
    ("s03_player", "#375592", "タイムラプスで、\n続けて見る。", "動画にして保存や共有もできます"),
    ("s05_compare", "#9C2E40", "最初の1枚と今日を、\n見くらべる。", "まんなかの線を左右に動かします"),
    ("s06_slot", "#56565B", "ひとことメモも\n残せる。", "写真はこのiPhoneの中だけに保存されます"),
]

def page(src_b64, color, title, sub):
    t = title.replace("\n", "<br>")
    return f"""<!doctype html><meta charset="utf-8"><style>
html,body{{margin:0;width:{W}px;height:{H}px;overflow:hidden;background:{color};font-family:"Noto Sans CJK JP",sans-serif;-webkit-font-smoothing:antialiased}}
h1{{position:absolute;left:104px;top:190px;margin:0;color:#fff;font-size:104px;line-height:1.28;font-weight:700;letter-spacing:.01em;font-feature-settings:"palt"}}
p{{position:absolute;left:108px;top:500px;margin:0;color:#fff;opacity:.84;font-size:46px;font-weight:500;font-feature-settings:"palt"}}
img{{position:absolute;left:120px;top:660px;width:1080px;border-radius:84px;box-shadow:0 30px 80px rgba(0,0,0,.34), 0 0 0 3px rgba(255,255,255,.16)}}
</style><h1>{t}</h1><p>{sub}</p><img src="data:image/png;base64,{src_b64}">"""

async def main():
    src = sys.argv[1]
    out = os.path.join(HERE, "screenshots")
    os.makedirs(out, exist_ok=True)
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
        pg = await (await b.new_context(viewport={"width": W, "height": H}, device_scale_factor=1)).new_page()
        n = 0
        for name, color, title, sub in SHOTS:
            f = os.path.join(src, name + ".png")
            if not os.path.exists(f):
                print("無い:", f); continue
            n += 1
            await pg.set_content(page(base64.b64encode(open(f, "rb").read()).decode(), color, title, sub))
            await pg.wait_for_timeout(300)
            await pg.screenshot(path=os.path.join(out, f"{n}.png"), type="png", clip={"x": 0, "y": 0, "width": W, "height": H})
            print(n, name)
        await b.close()

asyncio.run(main())
