import sys,numpy as np
from OCP.STEPControl import STEPControl_Reader
from OCP.TopExp import TopExp_Explorer
from OCP.TopAbs import TopAbs_EDGE, TopAbs_SOLID, TopAbs_FACE, TopAbs_REVERSED
from OCP.BRepAdaptor import BRepAdaptor_Curve
from OCP.GeomAbs import GeomAbs_Circle
from OCP.TopoDS import TopoDS
from OCP.Bnd import Bnd_Box
from OCP.BRepBndLib import BRepBndLib
from OCP.BRepFilletAPI import BRepFilletAPI_MakeFillet
from OCP.BRepMesh import BRepMesh_IncrementalMesh
from OCP.BRep import BRep_Tool
from OCP.TopLoc import TopLoc_Location
r=STEPControl_Reader();r.ReadFile(sys.argv[1]);r.TransferRoots();shape=r.OneShape()
def bb(s):
    b=Bnd_Box();BRepBndLib.Add_s(s,b);m,M=b.CornerMin(),b.CornerMax();return m.X(),m.Y(),m.Z(),M.X(),M.Y(),M.Z()
solids={}
ex=TopExp_Explorer(shape,TopAbs_SOLID)
while ex.More():
    s=ex.Current();b=bb(s)
    if b[3]-b[0]>38.5 and b[5]<3.5: solids['casing' if b[5]>0 else 'cover']=s
    ex.Next()
PLAN={'casing':[(19.5,3.195,.7),(18.5,3.195,.25),(19.5,-6.305,.2)],'cover':[(19.5,-6.805,.35),(19.0,-7.305,.45)]}
def fillet(s,plan):
    for R,Z,rad in plan:  # one radius at a time is more robust
        mk=BRepFilletAPI_MakeFillet(s);n=0
        e2=TopExp_Explorer(s,TopAbs_EDGE)
        while e2.More():
            e=TopoDS.Edge(e2.Current());c=BRepAdaptor_Curve(e)
            if c.GetType()==GeomAbs_Circle:
                ci=c.Circle()
                if abs(ci.Radius()-R)<.01 and abs(ci.Location().Z()-Z)<.01: mk.Add(rad,e);n+=1
            e2.Next()
        mk.Build()
        if mk.IsDone(): s=mk.Shape();print('  fillet r=%.2f z=%.3f rad=%.2f edges=%d ok'%(R,Z,rad,n))
        else: print('  FAILED',R,Z,rad)
    return s
def mesh(s):
    BRepMesh_IncrementalMesh(s,0.012,False,0.18,True)
    V,N,F=[],[],[];o=0
    fx=TopExp_Explorer(s,TopAbs_FACE)
    while fx.More():
        f=TopoDS.Face(fx.Current());loc=TopLoc_Location();t=BRep_Tool.Triangulation_s(f,loc)
        if t is not None:
            if not t.HasNormals(): t.ComputeNormals()
            tr=loc.Transformation();rev=f.Orientation()==TopAbs_REVERSED
            for i in range(1,t.NbNodes()+1):
                p=t.Node(i).Transformed(tr);V.append((p.X(),p.Y(),p.Z()))
                nn=t.Normal(i);
                from OCP.gp import gp_Dir
                d=gp_Dir(nn.X(),nn.Y(),nn.Z()).Transformed(tr);k=-1 if rev else 1;N.append((d.X()*k,d.Y()*k,d.Z()*k))
            for i in range(1,t.NbTriangles()+1):
                a,b,c=t.Triangle(i).Get()
                F.append((a-1+o,c-1+o,b-1+o) if rev else (a-1+o,b-1+o,c-1+o))
            o+=t.NbNodes()
        fx.Next()
    return np.array(V),np.array(N),np.array(F)
out={}
for k,s in solids.items():
    print(k);s=fillet(s,PLAN[k]);v,n,f=mesh(s);print('  verts',len(v),'faces',len(f));out[k+'_v']=v;out[k+'_n']=n;out[k+'_f']=f
np.savez('/home/user/occ/rounded.npz',**out)
