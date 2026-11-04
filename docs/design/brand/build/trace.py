import sys,pickle,time,numpy as np,potrace
S=sys.argv[1];M=pickle.load(open(S+'/work/masks.pkl','rb'))
def trace(m,turd=40):
    t=time.time();pl=potrace.Bitmap(~m).trace(turdsize=turd,alphamax=1.1,opticurve=True,opttolerance=.6)
    out=[]
    for c in pl:
        s=c.start_point;seg=[f'M{s.x:.1f} {s.y:.1f}']
        for g in c.segments:
            if g.is_corner:seg.append(f'L{g.c.x:.1f} {g.c.y:.1f}L{g.end_point.x:.1f} {g.end_point.y:.1f}')
            else:seg.append(f'C{g.c1.x:.1f} {g.c1.y:.1f} {g.c2.x:.1f} {g.c2.y:.1f} {g.end_point.x:.1f} {g.end_point.y:.1f}')
        out.append(''.join(seg)+'Z')
    print(len(pl),'curves',round(time.time()-t,1),'s');return ''.join(out)
P={k:trace(M[k]) for k in ['pin','road','green','halo','dark']}
pickle.dump(P,open(S+'/work/paths.pkl','wb'))
h,w=M['pin'].shape
RED='#D33F49'
svg=f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}"><path fill="{M['GREEN']}" fill-rule="evenodd" d="{P['green']}"/><path fill="{RED}" fill-rule="evenodd" d="{P['pin']}"/><path fill="#FFFFFF" fill-rule="evenodd" d="{P['road']}"/><path fill="#FFFFFF" fill-rule="evenodd" d="{P['halo']}"/><path fill="{M['DARK']}" fill-rule="evenodd" d="{P['dark']}"/></svg>'''
open(S+'/work/rebuilt.svg','w').write(svg);print('svg kb',len(svg)//1024)
