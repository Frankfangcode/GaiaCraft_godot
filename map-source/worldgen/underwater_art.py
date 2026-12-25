"""水底場景與人物的像素化：把原本的手繪圖轉成和大地圖一樣的密度（一格美術像素＝畫面 2px）。
輸出檔尺寸和原圖相同（場景節點、碰撞都不用動），只是每 2×2 一格、限色、整體往翡翠綠調。
用法：python3 underwater_art.py <專案根目錄>
"""
import sys, os, glob
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import npc_art

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def grade(rgb):
    """暗部偏深藍綠、亮部偏青，對比拉開一點"""
    rgb = rgb.astype(np.float32) / 255.0
    lum = (rgb * (0.3, 0.59, 0.11)).sum(axis=2, keepdims=True)
    mean = rgb.mean(axis=2, keepdims=True)
    rgb = mean + (rgb - mean) * 1.25
    cool = np.asarray((0.86, 1.06, 1.05), np.float32)
    rgb = rgb * (cool * (1 - lum) + np.asarray((1.0, 1.08, 1.02), np.float32) * lum)
    rgb = np.clip((rgb - 0.40) * 1.16 + 0.42, 0, 1)
    return rgb


def pixelize(im, pal=None, colors=56, tint=True):
    im = im.convert('RGBA')
    W, H = im.size
    w, h = (W + 1) // 2, (H + 1) // 2
    a = np.asarray(im).astype(np.float32)
    pad = np.zeros((h * 2, w * 2, 4), np.float32)
    pad[:H, :W] = a
    al = pad[..., 3:4] / 255.0
    pm = (pad[..., :3] * al).reshape(h, 2, w, 2, 3).sum(axis=(1, 3))
    asum = al.reshape(h, 2, w, 2, 1).sum(axis=(1, 3))
    rgb = pm / np.maximum(asum, 1e-3)
    solid = asum[..., 0] >= 2.0
    rgb = (grade(rgb) if tint else rgb / 255.0)
    d = np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w, None] - 0.5
    rgb = np.clip(rgb + d * (1.0 / 36.0), 0, 1)
    flat = Image.fromarray((rgb * 255).astype(np.uint8), 'RGB')
    if pal is None:
        q = flat.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    else:
        q = flat.quantize(palette=pal, dither=Image.Dither.NONE)
    out = np.dstack([np.asarray(q.convert('RGB')), np.where(solid, 255, 0).astype(np.uint8)])
    out[~solid] = 0
    big = np.repeat(np.repeat(out, 2, 0), 2, 1)[:H, :W]
    return Image.fromarray(big, 'RGBA'), q


if __name__ == '__main__':
    root = sys.argv[1]
    src = os.path.join(root, 'assets/maps/layered-v2/water')
    dst = os.path.join(root, 'assets/maps/layered-v2/water_px')
    os.makedirs(dst + '/props', exist_ok=True)
    base, pal = pixelize(Image.open(src + '/base.png'), colors=64)
    base.convert('RGB').quantize(colors=64, dither=Image.Dither.NONE).convert('RGB').save(dst + '/base.png', optimize=True)
    for p in sorted(glob.glob(src + '/props/*.png')):
        im, _ = pixelize(Image.open(p), colors=28)
        im.save(dst + '/props/' + os.path.basename(p), optimize=True)
    # 可閱讀的物件：先縮到實際顯示大小，再限色
    os.makedirs(os.path.join(root, 'assets/items/pixel'), exist_ok=True)
    for name, size in [('school_blackboard', 36), ('tea_shelf', 36), ('genealogy', 27)]:
        im = Image.open(os.path.join(root, 'assets/items', name + '.png')).convert('RGBA')
        im = im.crop(im.getbbox())
        k = size / max(im.size)
        px = npc_art.pixelize(im, max(8, round(im.height * k)), 20)
        side = max(px.size)
        sq = Image.new('RGBA', (side, side))
        sq.paste(px, ((side - px.width) // 2, side - px.height))
        sq.save(os.path.join(root, 'assets/items/pixel', name + '.png'))
        print(name, sq.size)
    g = npc_art.pixelize(Image.open(os.path.join(root, 'assets/items/old_house_memory.png')), 28, 14)
    side = max(g.size)
    sq = Image.new('RGBA', (side, side))
    sq.paste(g, ((side - g.width) // 2, 0))
    sq.save(os.path.join(root, 'assets/items/pixel/old_house_memory.png'))
    print('old_house_memory', sq.size)
    # 阿公的走路圖：2 欄 × 3 列，每格 20×30
    sheet = Image.open(os.path.join(root, 'assets/characters/Grandpa_sheet.png')).convert('RGBA')
    fw, fh = sheet.width // 2, sheet.height // 3
    out = Image.new('RGBA', (40, 90))
    for r in range(3):
        for c in range(2):
            f = sheet.crop((c * fw, r * fh, c * fw + fw, r * fh + fh))
            px = npc_art.pixelize(f, 28, 14, face=(0.0, 0.5) if r == 0 else (0.98, 0.99))
            n = np.asarray(px).copy()
            hair = (n[..., :3].min(axis=2) > 185) & (n[..., 3] > 0)        # 白髮每格各自限色會偏黃，統一拉回灰白
            v = n[..., :3].mean(axis=2)
            n[hair, 0], n[hair, 1], n[hair, 2] = v[hair] * 0.97, v[hair] * 0.98, np.minimum(255, v[hair] * 1.02)
            px = Image.fromarray(n, 'RGBA')
            out.paste(px, (c * 20 + (20 - px.width) // 2, r * 30 + 30 - px.height), px)
    out.save(os.path.join(root, 'assets/characters/pixel/Grandpa.png'))
    print('grandpa', out.size)
