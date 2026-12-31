#!/usr/bin/env python3
"""ストアのスクショに入れる見本の「写真」を作る。全部ここで描いた絵(他人の写真や素材は使わない)。
使い方: python3 ci/demo/make.py   → ci/demo/*.jpg (1080x1080)
Chrome で SVG を画像にする(playwright)。
"""
import asyncio, math, os, random, sys
from playwright.async_api import async_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
S = 1080

GRAIN = '''
<filter id="grain" x="0" y="0" width="100%" height="100%">
  <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="{seed}" result="n"/>
  <feColorMatrix in="n" type="matrix" values="0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 0 0.5  0 0 0 0.16 0"/>
  <feComposite operator="in" in2="SourceGraphic"/>
</filter>
<filter id="soft"><feGaussianBlur stdDeviation="14"/></filter>
<filter id="soft2"><feGaussianBlur stdDeviation="40"/></filter>
<radialGradient id="vig" cx="50%" cy="46%" r="75%">
  <stop offset="55%" stop-color="#000" stop-opacity="0"/><stop offset="100%" stop-color="#000" stop-opacity="0.34"/>
</radialGradient>
'''

def wrap(body, seed, defs=""):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">
<defs>{GRAIN.format(seed=seed)}{defs}</defs>
{body}
<rect width="{S}" height="{S}" fill="url(#vig)"/>
<rect width="{S}" height="{S}" fill="#fff" filter="url(#grain)" style="mix-blend-mode:overlay"/>
</svg>'''

# ---------- こども(真上から。毎月、同じ毛布の上で、くまのぬいぐるみと) ----------
ONESIE = ["#F4F1EA", "#CFE0EA", "#F3D9A8", "#DDE8CF", "#F2C9C2", "#C9D7EE", "#F6E7B4", "#D5E6DF", "#EAD3E2", "#F0D2B0", "#CBDDE6", "#F2E3C4"]

def blanket(seed):
    r = random.Random(1)  # 毛布は毎回同じ柄
    out = [f'<rect width="{S}" height="{S}" fill="#E9DFCF"/>']
    # ガーゼの格子
    for i in range(0, S + 1, 90):
        out.append(f'<rect x="{i}" y="0" width="45" height="{S}" fill="#DDD0BC" opacity="0.55"/>')
        out.append(f'<rect x="0" y="{i}" width="{S}" height="45" fill="#DDD0BC" opacity="0.55"/>')
    # しわ(ぼかした明暗)
    rr = random.Random(seed)
    for _ in range(5):
        x, y = rr.randint(0, S), rr.randint(0, S)
        a = rr.randint(0, 180)
        out.append(f'<ellipse cx="{x}" cy="{y}" rx="{rr.randint(260, 520)}" ry="{rr.randint(18, 40)}" transform="rotate({a} {x} {y})" fill="#8A7A62" opacity="0.10" filter="url(#soft)"/>')
        out.append(f'<ellipse cx="{x+30}" cy="{y+50}" rx="{rr.randint(260, 520)}" ry="{rr.randint(14, 30)}" transform="rotate({a} {x} {y})" fill="#fff" opacity="0.16" filter="url(#soft)"/>')
    # 窓からの光
    out.append(f'<polygon points="0,0 640,0 300,{S} 0,{S}" fill="#FFF6DD" opacity="0.20" filter="url(#soft2)"/>')
    return "".join(out)

def bear(x, y, s=1.0, rot=0):
    c, d = "#A9764B", "#8C5E39"
    return f'''<g transform="translate({x} {y}) rotate({rot}) scale({s})">
<ellipse cx="6" cy="14" rx="92" ry="120" fill="#5B4632" opacity="0.22" filter="url(#soft)"/>
<circle cx="-52" cy="-118" r="26" fill="{c}"/><circle cx="52" cy="-118" r="26" fill="{c}"/>
<circle cx="-52" cy="-118" r="13" fill="#D9B48E"/><circle cx="52" cy="-118" r="13" fill="#D9B48E"/>
<ellipse cx="-70" cy="10" rx="26" ry="48" transform="rotate(28 -70 10)" fill="{c}"/>
<ellipse cx="70" cy="10" rx="26" ry="48" transform="rotate(-28 70 10)" fill="{c}"/>
<ellipse cx="-44" cy="110" rx="32" ry="44" transform="rotate(14 -44 110)" fill="{c}"/>
<ellipse cx="44" cy="110" rx="32" ry="44" transform="rotate(-14 44 110)" fill="{c}"/>
<ellipse cx="-46" cy="128" rx="16" ry="20" fill="#D9B48E"/><ellipse cx="46" cy="128" rx="16" ry="20" fill="#D9B48E"/>
<ellipse cx="0" cy="36" rx="68" ry="84" fill="{c}"/>
<ellipse cx="0" cy="46" rx="40" ry="52" fill="#C99A6C"/>
<circle cx="0" cy="-74" r="66" fill="{c}"/>
<ellipse cx="0" cy="-56" rx="30" ry="24" fill="#E3C39E"/>
<ellipse cx="0" cy="-66" rx="9" ry="6" fill="#3B2A1E"/>
<path d="M0 -60 v10 M-10 -46 q10 8 20 0" stroke="#3B2A1E" stroke-width="3.5" fill="none" stroke-linecap="round"/>
<circle cx="-24" cy="-88" r="6.5" fill="#2E2118"/><circle cx="24" cy="-88" r="6.5" fill="#2E2118"/>
<path d="M-26 -8 q26 14 52 0 l6 12 q-32 16 -64 0 z" fill="#C4472F"/>
</g>'''

def baby(k, seed):
    r = random.Random(seed)
    g = 0.60 + 0.40 * (k / 11) ** 0.8          # 体の大きさ(0ヶ月 → 11ヶ月)
    skin, skin2 = "#F4CFB4", "#EDBE9F"
    cloth = ONESIE[k % len(ONESIE)]
    line = "#C9B79E"
    hair = "#4A3526"
    arm = [(-62, -148), (-150, -40), (-120, -150), (-158, -92)][k % 4]   # 左手の先(右は左右対称に少し崩す)
    arm_r = (-arm[0] + r.randint(-18, 18), arm[1] + r.randint(-22, 22))
    leg_open = 54 + r.randint(-8, 10)
    tilt = r.uniform(-5, 5)
    cx, cy = 470 + r.randint(-10, 10), 590 + r.randint(-8, 8)
    hair_amt = min(1.0, 0.25 + k * 0.075)
    eyes_open = k >= 2
    smile = k >= 3
    o = []
    o.append(f'<g transform="translate({cx} {cy}) rotate({tilt}) scale({g:.3f})">')
    o.append('<ellipse cx="14" cy="40" rx="190" ry="330" fill="#5B4632" opacity="0.20" filter="url(#soft)"/>')
    # 足
    for sx in (-1, 1):
        o.append(f'<path d="M{sx*44} 150 Q{sx*(leg_open+34)} 232 {sx*leg_open} 300" stroke="{cloth}" stroke-width="78" stroke-linecap="round" fill="none"/>')
        o.append(f'<ellipse cx="{sx*leg_open}" cy="312" rx="36" ry="44" transform="rotate({sx*-12} {sx*leg_open} 312)" fill="{skin}"/>')
    # 腕
    o.append(f'<path d="M-78 -40 Q{(arm[0]-78)/2 - 20} {(arm[1]-40)/2} {arm[0]} {arm[1]}" stroke="{cloth}" stroke-width="64" stroke-linecap="round" fill="none"/>')
    o.append(f'<circle cx="{arm[0]}" cy="{arm[1]}" r="33" fill="{skin}"/>')
    o.append(f'<path d="M78 -40 Q{(arm_r[0]+78)/2 + 20} {(arm_r[1]-40)/2} {arm_r[0]} {arm_r[1]}" stroke="{cloth}" stroke-width="64" stroke-linecap="round" fill="none"/>')
    o.append(f'<circle cx="{arm_r[0]}" cy="{arm_r[1]}" r="33" fill="{skin}"/>')
    # 胴(ロンパース)
    o.append(f'<path d="M-104 -66 Q-118 60 -88 176 Q0 226 88 176 Q118 60 104 -66 Q0 -112 -104 -66 Z" fill="{cloth}"/>')
    o.append(f'<path d="M-40 -88 Q0 -52 40 -88" stroke="{line}" stroke-width="5" fill="none" opacity="0.7"/>')
    for i in range(3):
        o.append(f'<circle cx="0" cy="{-30 + i*52}" r="7" fill="{line}" opacity="0.75"/>')
    o.append(f'<path d="M-88 176 Q0 226 88 176" stroke="{line}" stroke-width="5" fill="none" opacity="0.5"/>')
    # 頭
    o.append(f'<circle cx="-112" cy="-196" r="22" fill="{skin2}"/><circle cx="112" cy="-196" r="22" fill="{skin2}"/>')
    o.append(f'<circle cx="0" cy="-200" r="116" fill="{skin}"/>')
    # 髪(月が進むと増える)
    hy = -316 + 70 * hair_amt
    o.append(f'<path d="M-112 -232 Q-110 -330 0 -322 Q110 -330 112 -232 Q70 {hy+6} 20 {hy-6} Q10 {hy+16} -24 {hy} Q-70 {hy+10} -112 -232 Z" fill="{hair}" opacity="{0.55 + 0.45*hair_amt:.2f}"/>')
    if k < 3:
        o.append(f'<path d="M-6 -322 q10 -26 26 -12" stroke="{hair}" stroke-width="7" fill="none" stroke-linecap="round"/>')
    # 顔
    if eyes_open:
        o.append('<circle cx="-40" cy="-196" r="10" fill="#2E2118"/><circle cx="40" cy="-196" r="10" fill="#2E2118"/>')
        o.append('<circle cx="-37" cy="-200" r="3" fill="#fff"/><circle cx="43" cy="-200" r="3" fill="#fff"/>')
    else:
        o.append('<path d="M-52 -194 q12 10 24 0 M28 -194 q12 10 24 0" stroke="#2E2118" stroke-width="5" fill="none" stroke-linecap="round"/>')
    o.append('<circle cx="-66" cy="-164" r="20" fill="#F2A7A0" opacity="0.55"/><circle cx="66" cy="-164" r="20" fill="#F2A7A0" opacity="0.55"/>')
    if smile:
        o.append('<path d="M-20 -158 Q0 -134 20 -158 Q0 -148 -20 -158 Z" fill="#B5544B"/>')
    else:
        o.append('<path d="M-10 -156 q10 6 20 0" stroke="#B5544B" stroke-width="5" fill="none" stroke-linecap="round"/>')
    o.append('</g>')
    return "".join(o)

def kid(k):
    seed = 100 + k
    r = random.Random(seed)
    body = blanket(seed) + bear(826 + r.randint(-8, 8), 640 + r.randint(-8, 8), 1.0, r.uniform(-8, 8) + 6) + baby(k, seed)
    return wrap(body, seed)

# ---------- ペット(ねこ。毎月、同じ窓ぎわで) ----------
def cat(k):
    seed = 300 + k
    r = random.Random(seed)
    g = 0.52 + 0.48 * (k / 6) ** 0.7
    fur, fur2, dark = "#D8A465", "#EBCB9A", "#A8763F"
    cx, by = 560 + r.randint(-14, 14), 812
    tail = r.choice([1, -1])
    look = r.randint(-10, 10)
    wall = ["#DCE3DF", "#DDE2E0", "#E0E3DC", "#DBE1E2", "#DEE2DD", "#DDE3E1", "#DFE2DE"][k % 7]
    o = [f'<rect width="{S}" height="{S}" fill="{wall}"/>']
    # 窓
    o.append('<rect x="96" y="70" width="430" height="520" fill="#F7FAFA"/>')
    o.append(f'<rect x="96" y="70" width="430" height="520" fill="#BFD9E6" opacity="{0.55 + 0.05 * (k % 3):.2f}"/>')
    o.append('<path d="M96 590 L96 70 L526 70 L526 590" stroke="#F4F1EA" stroke-width="26" fill="none"/>')
    o.append('<path d="M311 70 V590 M96 330 H526" stroke="#F4F1EA" stroke-width="16"/>')
    o.append('<rect x="66" y="590" width="490" height="34" fill="#F4F1EA"/><rect x="66" y="624" width="490" height="10" fill="#B9B7AD" opacity="0.5"/>')
    # 鉢植え(月が進むと少し伸びる)
    ph = 60 + k * 16
    o.append(f'<path d="M830 624 q-4 {-ph*0.6} -40 {-ph} M830 624 q6 {-ph*0.7} 34 {-ph*1.05} M830 624 q0 {-ph*0.8} -4 {-ph*1.25}" stroke="#5E8A5A" stroke-width="9" fill="none" stroke-linecap="round"/>')
    for (dx, dy, a) in [(-40, -ph, -40), (34, -ph * 1.05, 35), (-4, -ph * 1.25, 0)]:
        o.append(f'<ellipse cx="{830+dx}" cy="{624+dy}" rx="20" ry="36" transform="rotate({a} {830+dx} {624+dy})" fill="#6E9C68"/>')
    o.append('<path d="M780 624 h100 l-14 96 h-72 z" fill="#C4734A"/><rect x="774" y="612" width="112" height="22" rx="4" fill="#B5643D"/>')
    # 床
    o.append(f'<rect x="0" y="720" width="{S}" height="360" fill="#C9A77E"/>')
    for i in range(6):
        o.append(f'<rect x="0" y="{720 + i*64}" width="{S}" height="3" fill="#A98860" opacity="0.5"/>')
    o.append(f'<rect x="0" y="706" width="{S}" height="16" fill="#F1EEE6"/>')
    # 窓の光
    o.append('<polygon points="120,740 560,740 760,1080 200,1080" fill="#FFF3D0" opacity="0.30" filter="url(#soft)"/>')
    # ラグ
    o.append(f'<ellipse cx="560" cy="850" rx="400" ry="96" fill="#7F9CA8"/><ellipse cx="560" cy="850" rx="360" ry="78" fill="none" stroke="#E8E2D2" stroke-width="6" stroke-dasharray="18 14"/>')
    # ねこ
    o.append(f'<g transform="translate({cx} {by}) scale({g:.3f})">')
    o.append('<ellipse cx="0" cy="10" rx="230" ry="34" fill="#3B2F22" opacity="0.28" filter="url(#soft)"/>')
    o.append(f'<path d="M{tail*150} -40 Q{tail*290} -30 {tail*270} -150 Q{tail*262} -196 {tail*236} -186" stroke="{fur}" stroke-width="44" fill="none" stroke-linecap="round"/>')
    o.append(f'<path d="M-170 0 Q-190 -210 0 -250 Q190 -210 170 0 Z" fill="{fur}"/>')
    o.append(f'<path d="M-70 0 Q-80 -130 0 -160 Q80 -130 70 0 Z" fill="{fur2}"/>')
    for i in (-1, 1):
        o.append(f'<path d="M{i*150} -90 q{i*-34} -10 {i*-48} 8 M{i*156} -130 q{i*-34} -12 {i*-50} 4" stroke="{dark}" stroke-width="12" fill="none" stroke-linecap="round" opacity="0.7"/>')
        o.append(f'<ellipse cx="{i*46}" cy="-6" rx="40" ry="24" fill="{fur2}"/>')
    hx = look
    o.append(f'<g transform="translate({hx} -300)">')
    o.append(f'<path d="M-118 -40 L-128 -168 L-34 -112 Z" fill="{fur}"/><path d="M118 -40 L128 -168 L34 -112 Z" fill="{fur}"/>')
    o.append('<path d="M-106 -70 L-112 -138 L-60 -106 Z" fill="#E9A9A0"/><path d="M106 -70 L112 -138 L60 -106 Z" fill="#E9A9A0"/>')
    o.append(f'<ellipse cx="0" cy="0" rx="132" ry="112" fill="{fur}"/>')
    o.append(f'<path d="M-20 -108 v44 M0 -112 v50 M20 -108 v44" stroke="{dark}" stroke-width="11" stroke-linecap="round" opacity="0.7"/>')
    o.append(f'<ellipse cx="0" cy="38" rx="64" ry="48" fill="{fur2}"/>')
    o.append('<ellipse cx="-52" cy="-6" rx="17" ry="21" fill="#2E2A1F"/><ellipse cx="52" cy="-6" rx="17" ry="21" fill="#2E2A1F"/>')
    o.append('<circle cx="-46" cy="-13" r="6" fill="#fff"/><circle cx="58" cy="-13" r="6" fill="#fff"/>')
    o.append('<path d="M-10 22 h20 l-10 12 z" fill="#D98880"/><path d="M0 34 v8 M0 42 q-14 14 -28 4 M0 42 q14 14 28 4" stroke="#6B4A2E" stroke-width="4.5" fill="none" stroke-linecap="round"/>')
    o.append('<path d="M-70 30 h-70 M-70 44 l-66 14 M70 30 h70 M70 44 l66 14" stroke="#fff" stroke-width="3.5" stroke-linecap="round" opacity="0.85"/>')
    o.append('</g></g>')
    return wrap("".join(o), seed)

# ---------- ふたり(毎年、同じ海辺で。うしろ姿) ----------
SKY = [("#F6C9A0", "#F2A77E", "#7FA7C4"), ("#C9DDF0", "#F3D7B6", "#6F9FC0"), ("#F3B6A6", "#E98F7B", "#6F8FB4"), ("#BFD4EE", "#F6E3C3", "#79A6C9")]

def pair(k):
    seed = 500 + k
    r = random.Random(seed)
    top, hor, sea = SKY[k % len(SKY)]
    defs = f'''<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{hor}"/></linearGradient>
<linearGradient id="sea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{sea}"/><stop offset="1" stop-color="#3F6E8F"/></linearGradient>'''
    o = [f'<rect width="{S}" height="600" fill="url(#sky)"/>']
    sx = 700 + r.randint(-40, 40)
    o.append(f'<circle cx="{sx}" cy="520" r="150" fill="#FFF2CF" opacity="0.5" filter="url(#soft2)"/><circle cx="{sx}" cy="520" r="62" fill="#FFF4D6"/>')
    for i in range(3):
        x, y = r.randint(60, 900), r.randint(90, 330)
        o.append(f'<ellipse cx="{x}" cy="{y}" rx="{r.randint(110, 190)}" ry="{r.randint(18, 30)}" fill="#fff" opacity="0.55" filter="url(#soft)"/>')
    o.append(f'<rect y="560" width="{S}" height="250" fill="url(#sea)"/>')
    o.append(f'<rect x="{sx-70}" y="566" width="140" height="230" fill="#FFF2CF" opacity="0.35" filter="url(#soft)"/>')
    for i in range(7):
        y = 600 + i * 30
        o.append(f'<path d="M{r.randint(0, 200)} {y} h{r.randint(200, 420)}" stroke="#fff" stroke-width="4" opacity="0.35" stroke-linecap="round"/>')
    o.append(f'<path d="M0 800 Q270 760 540 796 T{S} 786 V{S} H0 Z" fill="#E8D5B0"/>')
    o.append(f'<path d="M0 800 Q270 760 540 796 T{S} 786" stroke="#fff" stroke-width="12" fill="none" opacity="0.8"/>')
    # ふたり
    def person(x, h, coat, hair, long):
        p = [f'<g transform="translate({x} 940)">']
        p.append('<ellipse cx="40" cy="6" rx="120" ry="20" fill="#5B4632" opacity="0.25" filter="url(#soft)"/>')
        p.append(f'<path d="M-34 0 v{-h*0.46} M34 0 v{-h*0.46}" stroke="#39465A" stroke-width="52" stroke-linecap="round"/>')
        p.append(f'<path d="M-78 {-h*0.40} Q-92 {-h*0.80} -50 {-h*0.86} H50 Q92 {-h*0.80} 78 {-h*0.40} Q0 {-h*0.34} -78 {-h*0.40} Z" fill="{coat}"/>')
        p.append(f'<circle cx="0" cy="{-h*0.95}" r="52" fill="{hair}"/>')
        if long:
            p.append(f'<path d="M-52 {-h*0.95} Q-60 {-h*0.72} -30 {-h*0.70} H30 Q60 {-h*0.72} 52 {-h*0.95} Z" fill="{hair}"/>')
        p.append('</g>')
        return "".join(p)
    coats = [("#C8553D", "#F2E8CF"), ("#2F5D62", "#E9C46A"), ("#6D597A", "#EAEAEA"), ("#B56576", "#355070")]
    a, b = coats[k % len(coats)]
    dx = r.randint(-12, 12)
    o.append(person(430 + dx, 470, a, "#2B2320", False))
    o.append(person(610 + dx, 420, b, "#3A2A22", True))
    # つないだ手
    o.append(f'<path d="M{508+dx} 720 Q{520+dx} 760 {534+dx} 732" stroke="#F0C9A8" stroke-width="22" fill="none" stroke-linecap="round"/>')
    return wrap("".join(o), seed, defs)

JOBS = [(f"kid_{k:02d}", kid(k)) for k in range(12)] + [(f"pet_{k:02d}", cat(k)) for k in range(7)] + [(f"pair_{k:02d}", pair(k)) for k in range(4)]

async def main():
    only = sys.argv[1:] or None
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
        pg = await (await b.new_context(viewport={"width": S, "height": S}, device_scale_factor=1)).new_page()
        for name, svg in JOBS:
            if only and not any(name.startswith(o) for o in only): continue
            await pg.set_content(f'<body style="margin:0">{svg}</body>')
            await pg.screenshot(path=os.path.join(HERE, name + ".jpg"), type="jpeg", quality=88, clip={"x": 0, "y": 0, "width": S, "height": S})
        await b.close()

asyncio.run(main())
