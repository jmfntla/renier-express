import pickle,time,io,numpy as np,potrace,fitz
from PIL import Image,ImageDraw
Image.MAX_IMAGE_PIXELS=None
RED='#D33F49'
def load(S):
    return pickle.load(open(S+'/work/masks.pkl','rb')),pickle.load(open(S+'/work/paths.pkl','rb'))
def trace(m,turd=40):
    pl=potrace.Bitmap(~m).trace(turdsize=turd,alphamax=1.1,opticurve=True,opttolerance=.6);out=[]
    for c in pl:
        s=c.start_point;g=[f'M{s.x:.1f} {s.y:.1f}']
        for q in c.segments:
            g.append(f'L{q.c.x:.1f} {q.c.y:.1f}L{q.end_point.x:.1f} {q.end_point.y:.1f}' if q.is_corner else f'C{q.c1.x:.1f} {q.c1.y:.1f} {q.c2.x:.1f} {q.c2.y:.1f} {q.end_point.x:.1f} {q.end_point.y:.1f}')
        out.append(''.join(g)+'Z')
    return ''.join(out)
def bbox(m):
    ys,xs=np.where(m);return xs.min(),ys.min(),xs.max()+1,ys.max()+1
def layers_svg(layers):
    return ''.join(f'<path fill="{c}" fill-rule="evenodd" d="{d}"/>' for c,d in layers)
def svg_doc(inner,w,h,vb=None):
    vb=vb or f'0 0 {w} {h}'
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb}">{inner}</svg>'
def render(svg,px_w,px_h=None):
    d=fitz.open(stream=svg.encode(),filetype='svg');pg=d[0]
    z=px_w/pg.rect.width
    pm=pg.get_pixmap(matrix=fitz.Matrix(z,z),alpha=True)
    im=Image.frombytes('RGBA',(pm.width,pm.height),pm.samples)
    # MuPDF hands back premultiplied alpha
    a=np.asarray(im,float);al=a[...,3:4]/255;a[...,:3]=np.where(al>0,a[...,:3]/np.maximum(al,1e-6),0)
    return Image.fromarray(np.clip(a,0,255).astype(np.uint8),'RGBA')
def fit(layers,bb,canvas,target_d=None,target_box=None,bg=None,oy=0):
    """Place art so its bbox is centred on a square canvas; returns svg."""
    x0,y0,x1,y1=bb;bw,bh=x1-x0,y1-y0
    if target_d: s=target_d/((bw**2+bh**2)**.5)
    else: s=min(target_box[0]/bw,target_box[1]/bh)
    tx=canvas/2-s*(x0+x1)/2;ty=canvas/2-s*(y0+y1)/2+oy
    r=f'<rect width="{canvas}" height="{canvas}" fill="{bg}"/>' if bg else ''
    return svg_doc(r+f'<g transform="matrix({s:.5f} 0 0 {s:.5f} {tx:.3f} {ty:.3f})">{layers_svg(layers)}</g>',canvas,canvas),s
