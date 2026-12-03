from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

folder = Path(__file__).resolve().parents[3] / "docs/screenshots/super-admin"
for live_path in sorted(folder.glob("*-live.jpg")):
    stem = live_path.name.removesuffix("-live.jpg")
    reference_path = folder / f"{stem}-reference.jpg"
    if not reference_path.exists():
        continue
    with Image.open(live_path) as live, Image.open(reference_path) as reference:
        live = live.convert("RGB")
        reference = reference.convert("RGB")
        label_height = 34
        gap = 16
        canvas = Image.new("RGB", (live.width + reference.width + gap, max(live.height, reference.height) + label_height), "#d5e2da")
        canvas.paste(live, (0, label_height))
        canvas.paste(reference, (live.width + gap, label_height))
        draw = ImageDraw.Draw(canvas)
        draw.text((10, 9), "LIVE DEVELOPMENT", fill="#10201a")
        draw.text((live.width + gap + 10, 9), "REFERENCE", fill="#10201a")
        canvas.save(folder / f"{stem}-comparison.jpg", quality=88)
