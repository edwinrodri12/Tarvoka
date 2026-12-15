import argparse
from pathlib import Path
import numpy as np, vtk, json, hashlib
from vtk.util.numpy_support import numpy_to_vtk, vtk_to_numpy
from scipy.spatial.transform import Rotation
from PIL import Image, ImageDraw, ImageFont
from a04_fx_reference_audit import A, B, C, SOURCE_COMMIT, deform, ring_mesh

def smooth(a,b,x):
 t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def rgb(h):return np.array([int(h[i:i+2],16) for i in (0,2,4)])/255.
def lerp(a,b,t):return a+(b-a)*np.asarray(t)[...,None]
def sphere(seg,rings):
 a=np.arange(seg)*2*np.pi/seg
 r=[np.column_stack([np.sin(t)*np.cos(a),np.full(seg,np.cos(t)),np.sin(t)*np.sin(a)]) for t in np.linspace(0,np.pi,rings+2)[1:-1]]
 return ring_mesh(r,[[0,1,0],[0,-1,0]])
def loft(seg,st):
 a=np.arange(seg)*2*np.pi/seg
 return ring_mesh([np.column_stack([x+rx*np.cos(a),y+ry*np.sin(a),np.full(seg,z)]) for x,y,z,rx,ry in st],[st[0][:3],st[-1][:3]])
old_st=[(0,0,-.5,.03,.03),(0,0,-.23,.31,.29),(0,0,.16,.26,.23),(0,0,.5,.035,.035)]
new_st=[(0,0,-.50,.04,.035),(-.035,0,-.23,.28,.23),(.045,.025,.13,.19,.14),(-.07,.045,.50,.018,.022)]
def actor(v,f,col,scale,pos,rot,n=None):
 # VTK normals use outward winding and the normal matrix for the transform.
 R=Rotation.from_euler('YXZ',[rot[1],rot[0],rot[2]])
 vv=R.apply(v*scale)+pos
 pts=vtk.vtkPoints();pts.SetData(numpy_to_vtk(vv,deep=True))
 cells=vtk.vtkCellArray()
 for tri in f:cells.InsertNextCell(3);[cells.InsertCellPoint(int(j)) for j in tri]
 pd=vtk.vtkPolyData();pd.SetPoints(pts);pd.SetPolys(cells)
 if n is not None:
  nn=R.apply(n/scale);nn/=np.linalg.norm(nn,axis=1)[:,None]
  normals=numpy_to_vtk(nn.astype(np.float32),deep=True);normals.SetName('Normals');pd.GetPointData().SetNormals(normals)
 else:
  nf=vtk.vtkPolyDataNormals();nf.SetInputData(pd);nf.SplittingOff();nf.ConsistencyOn();nf.ComputePointNormalsOn();nf.Update();pd=nf.GetOutput()
 col=np.broadcast_to(col,(len(v),3));colors=numpy_to_vtk(np.uint8(np.clip(col,0,1)*255),deep=True,array_type=vtk.VTK_UNSIGNED_CHAR);colors.SetName('Color');pd.GetPointData().SetScalars(colors)
 mp=vtk.vtkPolyDataMapper();mp.SetInputData(pd);mp.SetColorModeToDirectScalars();mp.ScalarVisibilityOn()
 ac=vtk.vtkActor();ac.SetMapper(mp);pr=ac.GetProperty();pr.SetAmbient(.44);pr.SetDiffuse(.56);pr.SetSpecular(.04);pr.SetSpecularPower(9);pr.SetInterpolationToPhong()
 return ac

def render(new,phase,lod=13):
 ren=vtk.vtkRenderer();ren.SetBackground(.10,.145,.19);ren.AutomaticLightCreationOff()
 for pos,power in [((4,5,-5),.75),((-3,3,4),.32)]:
  light=vtk.vtkLight();light.SetLightTypeToSceneLight();light.SetPosition(*pos);light.SetFocalPoint(.2,1.6,1.0);light.SetIntensity(power);ren.AddLight(light)
 cnt=5 if lod==13 else 2; seg=12 if lod==13 else 8; rings=5 if lod==13 else 3
 v,f=sphere(seg,rings); dv,n=deform(v)
 aa=v@A;bb=v@B;cc=v@C;tone=np.clip(.83+.1*np.sin(aa+bb)+.07*np.cos(cc),.66,1)
 sv,sf=loft(seg,old_st)
 ren.AddActor(actor(sv,sf,rgb('41474b'),np.array([.25,.30,.40]),np.array([.18,1.31,.85]),(.8,0,0)))
 for i in range(cnt):
  t=(i+.45*phase)/cnt;sw=2*np.pi*t+phase;rise=.82 if cnt==5 else .59
  pos=np.array([.18+.14*np.sin(sw)+.08*t,1.40+rise*t,.85+.46*t]);size=(.25+.38*t)*( .82+.09*3)
  if new:size*=(.97+.03*np.cos(sw*2))/1.14
  sc=size*np.array([1.08+.10*np.cos(sw),.78+.08*np.sin(sw),.91+.08*np.cos(sw+1.2)])
  col=lerp(rgb('292f34'),rgb('575e64'),i/cnt)
  ren.AddActor(actor(dv if new else v*.5,f,col[None,:]*tone[:,None] if new else col,sc,pos,(.28*np.sin(sw),.35*t,.7*t+.4*phase),n if new else v))
 pulse=np.sin(np.pi*phase);fl=.5+.5*np.sin(2*np.pi*phase*3)
 scale=np.array([.42*(.87+.13*fl),.42*(.95+.05*pulse),.61*(.8+.2*fl)]) if new else np.array([.42,.42,.61])*(.82+.18*pulse)
 rot=(-.9,0,.12*np.sin(2*np.pi*phase*2)) if new else (.9,0,0)
 pos=np.array([.12,1.21,.88])
 for core in [False,True]:
  fv,ff=loft(8 if core else seg,new_st if new else old_st)
  if new:
   t=np.clip(fv[:,2]+.5,0,1);col=lerp(lerp(rgb('fff0ab'),rgb('ff9d35'),smooth(0,.48,t)),rgb('a92b15'),smooth(.48,1,t))
   if core:col*=rgb('ffdc83')
  else:col=rgb('ffdc83' if core else 'f68a25')
  ac=actor(fv,ff,col,scale*(np.array([.55,.58,.64+.08*pulse]) if new else np.array([.55,.58,.72])) if core else scale,pos+([0,.055,.06] if core else [0,0,0]),rot)
  ac.GetProperty().SetAmbient(.9);ac.GetProperty().SetDiffuse(.25);ren.AddActor(ac)
 cam=ren.GetActiveCamera();cam.ParallelProjectionOn();cam.SetFocalPoint(.20,1.6,1.0);cam.SetPosition(3.5,3.3,-2.6);cam.SetViewUp(0,1,0);cam.SetParallelScale(.85);ren.ResetCameraClippingRange()
 win=vtk.vtkRenderWindow();win.SetOffScreenRendering(1);win.SetSize(400,440);win.SetMultiSamples(4);win.AddRenderer(ren);win.Render()
 filt=vtk.vtkWindowToImageFilter();filt.SetInput(win);filt.ReadFrontBufferOff();filt.Update();im=filt.GetOutput();data=vtk_to_numpy(im.GetPointData().GetScalars()).reshape(440,400,3)[::-1].copy();win.Finalize();return Image.fromarray(data)

def main():
    parser = argparse.ArgumentParser(description="Render reconstructed A04 FX only, not Godot.")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--font", type=Path, default=None)
    args = parser.parse_args()
    out, font_path = args.out, args.font
    out.mkdir(parents=True, exist_ok=True)
    canvas=Image.new('RGB',(1200,982),(18,24,30));draw=ImageDraw.Draw(canvas)
    font=ImageFont.truetype(str(font_path),18) if font_path else ImageFont.load_default()
    font2=ImageFont.truetype(str(font_path),13) if font_path else ImageFont.load_default()
    draw.text((16,12),'A04 | Comparación independiente de geometría FX · LOD13 de referencia',font=font,fill='white')
    draw.text((16,37),'VTK, efectos aislados; no es Godot. Iluminación y materiales aproximados.',font=font2,fill=(180,190,200))
    metrics=[]
    for row,new in enumerate([False,True]):
     for col,phase in enumerate([0,.25,.5]):
      im=render(new,phase);x=400*col;y=62+row*460;canvas.paste(im,(x,y));draw.text((x+8,y+441),f'{"Candidato" if new else "Anterior"} · fase {phase:.2f}',font=font2,fill='white')
      a=np.asarray(im);metrics.append({'candidate':new,'phase':phase,'foreground_pixels':int((np.max(np.abs(a.astype(int)-a[0,0].astype(int)),axis=2)>12).sum())})
    path=out/'A04_FX_comparacion_independiente.png';canvas.save(path)
    report={'source_commit':SOURCE_COMMIT,'renderer':'VTK '+vtk.vtkVersion.GetVTKVersion(),'scope':'Independent reconstructed effects only, reference sphere tessellation and approximate shading/emission; not a Godot framebuffer. No fuselage, no tactical or runtime validation.','frames':metrics,'sheet_sha256':hashlib.sha256(path.read_bytes()).hexdigest()}
    (out/'A04_FX_comparacion_independiente.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))


if __name__ == "__main__":
    main()
