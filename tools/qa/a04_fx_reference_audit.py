import argparse
import numpy as np, json, hashlib
from collections import Counter
from pathlib import Path
from scipy.spatial.transform import Rotation
A=np.array([4.2,3.1,-2.7]); B=np.array([-2.3,5,3.7]); C=np.array([3.4,-2.6,4.1])
def deform(n):
 a=n@A;b=n@B;c=n@C
 r=1+.085*np.sin(a)*np.cos(b)+.055*np.sin(c)
 g=.085*(np.cos(a)[:,None]*np.cos(b)[:,None]*A-np.sin(a)[:,None]*np.sin(b)[:,None]*B)+.055*np.cos(c)[:,None]*C
 tang=g-n*np.sum(g*n,axis=1)[:,None]
 normals=n-tang/r[:,None];normals/=np.linalg.norm(normals,axis=1)[:,None]
 return n*r[:,None]*.5,normals

def ring_mesh(rings, poles):
 rings=np.array(rings); k,m,_=rings.shape
 v=np.vstack([rings.reshape(-1,3),poles]);faces=[]
 for j in range(k-1):
  for i in range(m):
   a=j*m+i;b=(j+1)*m+i;c=(j+1)*m+(i+1)%m;d=j*m+(i+1)%m
   faces.extend([[a,b,c],[a,c,d]])
 for i in range(m):
  faces.extend([[k*m,i,(i+1)%m],[k*m+1,(k-1)*m+(i+1)%m,(k-1)*m+i]])
 f=np.array(faces); tri=v[f]; cr=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]); center=(v.min(0)+v.max(0))/2
 # Orient consistently globally; ring ordering is consistent, so no per-face repair.
 if np.sum(np.einsum('ij,ij->i',cr,tri.mean(1)-center))<0:f=f[:,::-1]
 return v,f

def metrics(v,f,n=None):
 tri=v[f]; cross=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]); area=np.linalg.norm(cross,axis=1)/2
 e=Counter(tuple(sorted((int(x),int(y)))) for face in f for x,y in zip(face,np.roll(face,-1)))
 directed=Counter((int(x),int(y)) for face in f for x,y in zip(face,np.roll(face,-1)))
 vol=np.einsum('ij,ij->i',tri[:,0],np.cross(tri[:,1],tri[:,2])).sum()/6
 out=dict(vertices=len(v),triangles=len(f),edges=len(e),euler=len(v)-len(e)+len(f),non_manifold_edges=sum(x!=2 for x in e.values()),inconsistent_winding_edges=sum(directed[a,b]!=directed[b,a] for a,b in e),min_triangle_area=float(area.min()),signed_volume=float(vol))
 if n is not None:
  face_n=cross/(area[:,None]*2); avg=n[f].mean(1);out['min_face_vs_analytic_normal_dot']=float(np.einsum('ij,ij->i',face_n,avg).min())
 assert out['euler']==2 and out['non_manifold_edges']==0 and out['inconsistent_winding_edges']==0 and vol>0 and area.min()>1e-8
 return out
SOURCE_COMMIT = "f2c980aa016800721d40370eac6bf77d20dc79c2"

def audit():
    smoke={};flame={}
    for seg,rings in [(8,3),(12,5)]:
     a=np.arange(seg)*2*np.pi/seg
     r=[np.column_stack([np.sin(t)*np.cos(a),np.full(seg,np.cos(t)),np.sin(t)*np.sin(a)]) for t in np.linspace(0,np.pi,rings+2)[1:-1]]
     v,f=ring_mesh(r,[[0,1,0],[0,-1,0]])
     d,n=deform(v);smoke[str(seg)]={'reference':metrics(v*.5,f),'deformed':metrics(d,f,n),'radius_min':float(np.linalg.norm(d,axis=1).min()),'radius_max':float(np.linalg.norm(d,axis=1).max())}
     assert smoke[str(seg)]['deformed']['min_face_vs_analytic_normal_dot']>0
     stations=[(0,0,-.50,.04,.035),(-.035,0,-.23,.28,.23),(.045,.025,.13,.19,.14),(-.07,.045,.50,.018,.022)]
     prev=[(0,0,-.5,.03,.03),(0,0,-.23,.31,.29),(0,0,.16,.26,.23),(0,0,.5,.035,.035)]
     def loft(st):return ring_mesh([np.column_stack([x+rx*np.cos(a),y+ry*np.sin(a),np.full(seg,z)]) for x,y,z,rx,ry in st],[st[0][:3],st[-1][:3]])
     fv,ff=loft(stations); ov,of=loft(prev); flame[str(seg)]={'reference':metrics(ov,of),'tapered':metrics(fv,ff)}
     # geometry-derived bounds at sampled phase, Godot's YXZ default order equivalent here (Y=0)
     phases=np.linspace(0,1,1001); mins=[];maxs=[];tip_y=[]
     for p in phases:
      flick=.5+.5*np.sin(2*np.pi*p*3); pulse=np.sin(np.pi*p)
      scale=np.array([.42*(.87+.13*flick),.42*(.95+.05*pulse),.61*(.8+.2*flick)])
      rot=Rotation.from_euler('XZ',[-.9,.12*np.sin(2*np.pi*p*2)]) # numeric reference, y-axis rotation zero
      # Godot YXZ rotation: R_x * R_z. scipy intrinsic XZ above.
      trans=rot.apply(fv*scale)+[.12,1.21,.88];mins.append(trans.min(0));maxs.append(trans.max(0));tip_y.append(rot.apply([0,0,scale[2]])[1])
     flame[str(seg)]['sampled_bounds']={'min':np.min(mins,0).tolist(),'max':np.max(maxs,0).tolist(),'min_tip_rise':float(min(tip_y))}
     assert min(tip_y)>0
    report={'source_commit':SOURCE_COMMIT,'method':'Independent mathematical reconstruction from source formulas; sphere ring sampling is a representative reference mesh, not Godot SphereMesh output. No actual renderer or APK execution.','smoke':smoke,'flame':flame,'phase_samples_per_flame_mesh':1001,'status':'PASS independent mesh topology and orientation checks only'}
    return report


def main():
    parser = argparse.ArgumentParser(description="Independent A04 reference geometry audit (not Godot).")
    parser.add_argument("--out", type=Path, required=True, help="Output JSON path")
    args = parser.parse_args()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    report = audit()
    args.out.write_text(json.dumps(report, indent=2) + "\n")
    print("PASS independent A04 reference topology; SHA-256", hashlib.sha256(args.out.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
