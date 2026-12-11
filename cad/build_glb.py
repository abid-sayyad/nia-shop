import trimesh,numpy as np,json,re
CEN=np.array([196.36000693,-106.96725547,0.0])
R=np.array([[0,1,0],[-1,0,0],[0,0,1]],float)  # USB-C (+x) to the bottom (-y)
def load(p): return trimesh.load(p,force='scene',process=False)
fine,raw=load('fine.glb'),load('raw.glb')
def parts(scene,pred):
    out=[]
    for node in scene.graph.nodes_geometry:
        if pred(node):
            T,g=scene.graph[node];m=scene.geometry[g]
            v=trimesh.transform_points(m.vertices,T)*1000-CEN
            v=v@R.T
            n=None
            if 'vertex_normals' in m._cache.cache or True:
                nn=m.vertex_normals@T[:3,:3].T@R.T
                n=nn/np.linalg.norm(nn,axis=1,keepdims=True).clip(1e-9)
            out.append((v,np.asarray(m.faces),n))
    return out
def merge(lst):
    V,F,N,o=[],[],[],0
    for v,f,n in lst: V.append(v);F.append(f+o);N.append(n);o+=len(v)
    return np.vstack(V),np.vstack(F),np.vstack(N)
groups={
 'casing':(fine,lambda n:n.startswith('NEW_CASING')),
 'cover':(fine,lambda n:n.startswith('COVER_')),
 'pcb':(fine,lambda n:n.startswith('FLIP_PENDANT_PCB')),
 'glass':(raw,lambda n:n.startswith('GLASS')),
 'usb':(raw,lambda n:n.startswith('USB_C_RECEPTACLE')),
 'chips':(raw,lambda n:not n.startswith(('NEW_CASING','COVER_','FLIP_PENDANT_PCB','GLASS','USB_C','LED_0402','PINSARRAY','LEAD-SOT','TIEBAR','THERMALPIN','PIN1'))),
 'pins':(raw,lambda n:n.startswith(('PINSARRAY','LEAD-SOT','TIEBAR','THERMALPIN'))),
}
sc=trimesh.Scene()
RZ=np.load('/home/user/occ/rounded.npz')
for k in ('casing','cover'): groups[k]=None
for name,spec in groups.items():
    if spec is None:
        v=(RZ[name+'_v']-CEN)@R.T;n=RZ[name+'_n']@R.T;f=RZ[name+'_f']
        top=v[:,2]>v[:,2].max()-1e-3;print(name,'top normals z mean',n[top,2].mean().round(2))
    else:
        scene,pred=spec;v,f,n=merge(parts(scene,pred))
    m=trimesh.Trimesh(v.astype(np.float32),f,vertex_normals=n.astype(np.float32),process=False)
    sc.add_geometry(m,node_name=name,geom_name=name)
    print(name,len(v),len(f),np.round(v.min(0),2),np.round(v.max(0),2))
glb=trimesh.exchange.gltf.export_glb(sc,include_normals=True)
open('/home/user/nia-hero/nia.glb','wb').write(glb);print('glb bytes',len(glb))
# LED centres on the top side
leds=[]
for node in raw.graph.nodes_geometry:
    if node.startswith('LED_0402'):
        T,g=raw.graph[node];b=trimesh.transform_points(raw.geometry[g].bounds,T)*1000
        c=b.mean(0)-CEN
        if c[2]<1: continue
        c=c@R.T; e=np.abs((b[1]-b[0])@R.T)
        leds.append([round(c[0],3),round(c[1],3),1 if e[0]>e[1] else 0])
leds.sort(key=lambda a:(-a[1],a[0]))
print('leds',len(leds),'ztop 2.1')
json.dump(leds,open('/home/user/cad/leds.json','w'),separators=(',',':'))
