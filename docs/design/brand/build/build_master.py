import sys,time,fitz,numpy as np,potrace,pickle
from PIL import Image,ImageDraw
Image.MAX_IMAGE_PIXELS=None
S=sys.argv[1]
SC=6; X0,Y0,X1,Y1=400,100,1060,620      # working window in PDF points
W,H=(X1-X0)*SC,(Y1-Y0)*SC
d=fitz.open(S+'/canva/logo.pdf');p=d[0];dr=p.get_drawings(extended=True)
def mask_of(idxs,clip=None):
    nd=fitz.open();pg=nd.new_page(width=1440,height=810);sh=pg.new_shape()
    for i in idxs:
        x=dr[i]
        for it in x['items']:
            if it[0]=='l':sh.draw_line(it[1],it[2])
            elif it[0]=='c':sh.draw_bezier(it[1],it[2],it[3],it[4])
            elif it[0]=='re':sh.draw_rect(it[1])
            elif it[0]=='qu':sh.draw_quad(it[1])
        sh.finish(fill=(0,0,0),color=None,even_odd=bool(x.get('even_odd')),closePath=True)
    sh.commit()
    pm=pg.get_pixmap(matrix=fitz.Matrix(SC,SC),clip=fitz.Rect(X0,Y0,X1,Y1),colorspace=fitz.csGRAY,alpha=False)
    a=np.frombuffer(pm.samples,np.uint8).reshape(pm.height,pm.width)
    m=a<128
    if clip:
        c=np.zeros_like(m);x0,y0,x1,y1=[int(round(v)) for v in ((clip[0]-X0)*SC,(clip[1]-Y0)*SC,(clip[2]-X0)*SC,(clip[3]-Y0)*SC)]
        c[max(y0,0):y1,max(x0,0):x1]=True;m&=c
    return m
pin=mask_of([4])|mask_of([9])
# each road piece keeps its own Canva clip rect, then is limited to the pin
road=np.zeros((H,W),bool)
clips={14:17,16:15,18:17,20:19,22:21,24:23}
for i in [14,16,18,20,22,24]+list(range(26,39)):
    c=dr[clips.get(i,25)]['scissor'] if 'scissor' in dr[clips.get(i,25)] else dr[clips.get(i,25)]['rect']
    road|=mask_of([i],tuple(c))
print('pin px',pin.sum(),'road px',road.sum(),'road outside pin',(road&~pin).sum())
def place(path_img,path_mask,tr,flip=False):
    a,_,_,dd,e,f=tr
    rgb=Image.open(path_img).convert('L');al=Image.open(path_mask).convert('L')
    if flip:rgb=rgb.transpose(Image.FLIP_LEFT_RIGHT);al=al.transpose(Image.FLIP_LEFT_RIGHT)
    wpt,hpt=abs(a),abs(dd);left=e-wpt if a<0 else e;top=f
    size=(int(round(wpt*SC)),int(round(hpt*SC)))
    rgb=rgb.resize(size,Image.BICUBIC);al=al.resize(size,Image.BICUBIC)
    ca=Image.new('L',(W,H),0);cl=Image.new('L',(W,H),255)
    off=(int(round((left-X0)*SC)),int(round((top-Y0)*SC)))
    ca.paste(al,off);cl.paste(rgb,off)
    return np.asarray(ca,float)/255,np.asarray(cl,float)
ri=p.get_image_info(xrefs=True);tr={x['xref']:x['transform'] for x in ri}
ta,tl=place(S+'/work/embed0.png',S+'/work/embed0_mask.png',tr[16])
ra,rl=place(S+'/work/embed1.png',S+'/work/embed1_mask.png',tr[32],flip=True)
green=ta>.5
halo=ra>.5
dark=(ra*(255-rl)/(255-61))>.5
# fill holes in the halo so no red peeks through the wheel hub / fork
from scipy import ndimage as ni
filled=ni.binary_fill_holes(halo);holes=filled&~halo
print('halo holes px',holes.sum());halo=filled
g=np.asarray(Image.open(S+'/work/embed0.png').convert('RGB'));gm=np.asarray(Image.open(S+'/work/embed0_mask.png').convert('L'))>250
r=np.asarray(Image.open(S+'/work/embed1.png').convert('RGB'));rm=np.asarray(Image.open(S+'/work/embed1_mask.png').convert('L'))>250
def med(px):return '#%02X%02X%02X'%tuple(int(v) for v in np.median(px,axis=0))
GREEN=med(g[gm]);L=r[rm];DARK=med(L[L.sum(1)<400]);print('green',GREEN,'dark',DARK)
pickle.dump(dict(pin=pin,road=road&pin,green=green,halo=halo,dark=dark,SC=SC,win=(X0,Y0,X1,Y1),GREEN=GREEN,DARK=DARK),open(S+'/work/masks.pkl','wb'))
