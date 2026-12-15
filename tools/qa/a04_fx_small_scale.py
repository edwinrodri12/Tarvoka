"""Exploratory small-scale FX comparison; not native or Android evidence."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
import vtk
from a04_fx_reference_preview import render, SOURCE_COMMIT

PHASES = (0.0, 0.25, 0.5, 0.75, 1.0)
WIDTHS = (8, 12, 16, 24, 32, 64)


def counts(image, background):
    rgb = np.asarray(image.convert('RGB'), dtype=np.int16)
    delta = np.abs(rgb - background).max(axis=2)
    r, g, b = rgb.transpose(2, 0, 1)
    warm = (r >= 100) & (r - g >= 20) & (g - b >= 10)
    return dict(foreground=int((delta > 12).sum()), warm=int(warm.sum()))


def review(out, font_path=None):
    out.mkdir(parents=True, exist_ok=True)
    report = dict(source_commit=SOURCE_COMMIT, renderer='VTK '+vtk.vtkVersion.GetVTKVersion(),
                  scope='Isolated reconstructed effects, fixed camera/light, common crop per LOD family. Width is FX crop, not entire unit. LOD6 and LOD8 use the same reference FX geometry. No Godot, Android, accessibility or approval claim.',
                  thresholds={'foreground_max_RGB_delta': '>12', 'warm': 'R>=100, R-G>=20, G-B>=10'}, families={})
    font = ImageFont.truetype(str(font_path), 18) if font_path else ImageFont.load_default()
    small = ImageFont.truetype(str(font_path), 13) if font_path else ImageFont.load_default()
    sheet = Image.new('RGB', (1040, 850), (18,24,30))
    draw = ImageDraw.Draw(sheet)
    draw.text((16,12),'A04 | Efectos aislados a escala reducida',font=font,fill='white')
    draw.text((16,38),'Reconstruccion VTK; ancho del recorte FX, no de la unidad ni del mapa.',font=small,fill=(180,190,200))
    for group, lod in enumerate((6,13)):
        frames = {(new,p):render(new,p,lod) for new in (False,True) for p in PHASES}
        bg = np.array(frames[False,0.0].getpixel((0,0)),dtype=np.int16)
        union = np.zeros((440,400),dtype=bool)
        for frame in frames.values():
            arr = np.asarray(frame,dtype=np.int16)
            union |= np.abs(arr-bg).max(axis=2)>12
        ys,xs = np.where(union)
        assert len(xs)>0
        crop = (max(0,int(xs.min())-3),max(0,int(ys.min())-3),min(400,int(xs.max())+4),min(440,int(ys.max())+4))
        w,h = crop[2]-crop[0],crop[3]-crop[1]
        result = dict(crop=list(crop), background=bg.tolist(), frames=[])
        for new in (False,True):
            for phase in PHASES:
                im = frames[new,phase].crop(crop)
                values = {str(width):counts(im.resize((width,max(1,round(h*width/w))),Image.Resampling.LANCZOS),bg) for width in WIDTHS}
                result['frames'].append(dict(candidate=new,phase=phase,widths=values))
                if phase in (0.0,0.5):
                    row = (2 if new else 0)+(1 if phase==0.5 else 0)
                    y = 85+group*378+row*84
                    draw.text((14,y+12),f'{"Nuevo" if new else "Anterior"} {phase:.2f}',font=small,fill='white')
                    for i,width in enumerate(WIDTHS):
                        thumb=im.resize((width,max(1,round(h*width/w))),Image.Resampling.LANCZOS)
                        thumb.thumbnail((100,76),Image.Resampling.LANCZOS)
                        x=180+i*140
                        sheet.paste(thumb,(x+(100-thumb.width)//2,y+(76-thumb.height)//2))
                        if row==0: draw.text((x,y-18),f'{width} px',font=small,fill=(180,190,200))
        result['summary']={str(width):{str(new):{metric:[min(v),max(v)] for metric in ('foreground','warm') for v in [[f['widths'][str(width)][metric] for f in result['frames'] if f['candidate']==new]]} for new in (False,True)} for width in WIDTHS}
        report['families']['LOD6/8' if lod==6 else 'LOD13']=result
        draw.text((14,63+group*378),f'LOD {"6/8" if lod==6 else "13"}',font=font,fill=(140,200,255))
    path=out/'A04_FX_escala_reducida.png'
    sheet.save(path)
    report['sheet_sha256']=hashlib.sha256(path.read_bytes()).hexdigest()
    (out/'A04_FX_escala_reducida.json').write_text(json.dumps(report,indent=2)+'\n')
    return report


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,required=True)
    parser.add_argument('--font',type=Path)
    args=parser.parse_args()
    report=review(args.out,args.font)
    print(json.dumps({name:data['summary'] for name,data in report['families'].items()},indent=2))
