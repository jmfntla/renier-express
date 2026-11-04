import sys,glob,os,numpy as np
from xml.dom import minidom
from PIL import Image
OUT=sys.argv[1];S=sys.argv[2]
for f in sorted(glob.glob(OUT+'/**/*.png',recursive=True)):
    i=Image.open(f);print(f[len(OUT)+1:],i.size,i.mode,os.path.getsize(f)//1024,'KB')
for f in glob.glob(OUT+'/vector/*.svg'):minidom.parse(f);print('xml ok',os.path.basename(f),os.path.getsize(f)//1024,'KB')
def maxr(f):
    a=np.asarray(Image.open(f).convert('RGBA'))[...,3]>8;h,w=a.shape;ys,xs=np.where(a)
    return round(float(np.hypot(xs+.5-w/2,ys+.5-h/2).max()),1),a.shape
print('foreground max radius (limit 313):',maxr(OUT+'/icon/app_icon_foreground.png'))
print('monochrome max radius (limit 313):',maxr(OUT+'/icon/app_icon_monochrome.png'))
print('splash max radius (limit 384):',maxr(OUT+'/splash/splash_mark.png'))
a=np.asarray(Image.open(OUT+'/icon/app_icon.png'));print('app_icon corners',a[0,0],a[-1,-1],a[0,-1])
n=np.asarray(Image.open(OUT+'/notification/drawable-xxxhdpi/ic_notification.png'));print('notif rgb min',n[...,:3].min(),'alpha range',n[...,3].min(),n[...,3].max())
m=np.asarray(Image.open(OUT+'/icon/app_icon_monochrome.png'));print('mono rgb min',m[...,:3].min())
# contact sheet: how each lands on real backgrounds
def circ(px,fg,bg=(255,255,255),tint=None):
    f=Image.open(fg).convert('RGBA')
    if tint:
        al=f.split()[3];f=Image.new('RGBA',f.size,tint+(255,));f.putalpha(al)
    b=Image.new('RGBA',f.size,bg+(255,));b.alpha_composite(f)
    c=1024*18//108;b=b.crop((c,c,1024-c,1024-c)).resize((px*4,px*4),Image.LANCZOS)
    from PIL import ImageDraw
    m=Image.new('L',(px*4,px*4),0);ImageDraw.Draw(m).ellipse((0,0,px*4-1,px*4-1),fill=255)
    b.putalpha(m);return b.resize((px,px),Image.LANCZOS)
sh=Image.new('RGB',(1040,620),(236,239,243));sh.paste((28,32,40),(520,0,1040,620))
x=30
for px in(160,96,48):
    t=circ(px,OUT+'/icon/app_icon_foreground.png');sh.paste(t,(x,24),t)
    t=circ(px,OUT+'/icon/app_icon_foreground.png');sh.paste(t,(x+520,24),t);x+=px+24
x=30
for px in(160,96,48):
    t=circ(px,OUT+'/icon/app_icon_monochrome.png',bg=(214,227,255),tint=(30,60,120));sh.paste(t,(x,200),t)
    t=circ(px,OUT+'/icon/app_icon_monochrome.png',bg=(30,50,90),tint=(190,210,250));sh.paste(t,(x+520,200),t);x+=px+24
l=Image.open(OUT+'/in_app/3.0x/logo_full.png').convert('RGBA');l.thumbnail((240,240))
sh.paste(l,(30,380),l);sh.paste(l,(550,380),l)
p=Image.open(OUT+'/in_app/2.0x/logo_pin.png').convert('RGBA');sh.paste(p,(300,380),p);sh.paste(p,(820,380),p)
p=Image.open(OUT+'/in_app/logo_pin.png').convert('RGBA');sh.paste(p,(390,380),p);sh.paste(p,(910,380),p)
for i,(n,xx) in enumerate((('xxxhdpi',300),('xhdpi',410),('mdpi',470))):
    t=Image.open(f"{OUT}/notification/drawable-{n}/ic_notification.png").convert('RGBA');sh.paste(t,(xx+520,500),t)
    a=t.split()[3];k=Image.new('RGBA',t.size,(40,44,52,255));k.putalpha(a);sh.paste(k,(xx,500),k)
sh.save(S+'/work/final_sheet.png')
