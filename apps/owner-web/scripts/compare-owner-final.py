from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageStat
import json
root=Path(__file__).resolve().parents[3]/'docs/screenshots/final'
manifest=[]
for fixture in sorted(root.glob('*-fixture.png')):
    stem=fixture.name.removesuffix('-fixture.png')
    reference=root/f'{stem}-reference.png'
    if not reference.exists(): continue
    a=Image.open(reference).convert('RGB'); b=Image.open(fixture).convert('RGB')
    if a.size != b.size: raise ValueError(stem)
    w,h=a.size
    canvas=Image.new('RGB',(w*2,h+32),'#dfe7e1')
    canvas.paste(a,(0,32));canvas.paste(b,(w,32))
    draw=ImageDraw.Draw(canvas)
    draw.text((12,8),'REFERENCE',fill='#10201a')
    draw.text((w+12,8),'FIXTURE RENDER',fill='#10201a')
    target=root/f'{stem}-comparison.png'
    canvas.save(target,optimize=True)
    diff=ImageStat.Stat(ImageChops.difference(a,b)).mean
    manifest.append({'screen':stem,'reference':reference.name,'fixture':fixture.name,'comparison':target.name,'mean_rgb_difference':round(sum(diff)/3,1)})
(root/'manifest.json').write_text(json.dumps({'source':'Development-only seeded fixtures; no authenticated Playwright session','comparisons':manifest},indent=2))
print(f'{len(manifest)} side-by-side comparisons')
