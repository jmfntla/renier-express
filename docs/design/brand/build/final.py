import sys,os;S,OUT=sys.argv[1],sys.argv[2];sys.path.insert(0,S+'/work')
from lib import *
from scipy import ndimage as ni
M,P=load(S)
for d in ['vector','icon','splash','in_app/2.0x','in_app/3.0x']+[f'notification/drawable-{x}' for x in('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi')]:
    os.makedirs(f'{OUT}/{d}',exist_ok=True)
pin,road,halo,dark=M['pin'],M['road'],M['halo'],M['dark']
# Take the red out from under the road where it meets the pin's outer edge, so
# no red fringe survives anti-aliasing. Inner road edges keep a 3px red underlap,
# so no seam opens on coloured backgrounds.
red=pin&~ni.binary_erosion(road|~pin,iterations=3)
# Tiles and rider come from low-res bitmaps: smooth before tracing so the curves
# follow the shape rather than the source pixels.
def smooth(m,s):return ni.gaussian_filter(m.astype(np.float32),s)>.5
green=smooth(M['green'],11);halo=smooth(halo,3);dark=smooth(dark,3)
P['red']=trace(red);P['green']=trace(green);P['halo']=trace(halo);P['dark']=trace(dark)
full=[(M['GREEN'],P['green']),(RED,P['red']),('#FFFFFF',P['road']),('#FFFFFF',P['halo']),(M['DARK'],P['dark'])]
pinL=full[1:]
bbF=bbox(pin|M['green']);bbP=bbox(pin)
g=int(M['SC']*2.5)
mono=trace((pin&~(road|ni.binary_dilation(dark,iterations=g)))|dark)
notif=trace(pin&~road)
def crop_svg(layers,bb,pad=0):
    x0,y0,x1,y1=[int(v) for v in bb];w,h=x1-x0+2*pad,y1-y0+2*pad
    return svg_doc(layers_svg(layers),w,h,f'{x0-pad} {y0-pad} {w} {h}')
vec={'logo_full':crop_svg(full,bbF),'logo_pin':crop_svg(pinL,bbP),'logo_pin_mono':crop_svg([('#000000',mono)],bbP),'notification':crop_svg([('#000000',notif)],bbP)}
for k,v in vec.items():open(f'{OUT}/vector/{k}.svg','w').write(v)
def sq(layers,bb,canvas,h,bg=None):
    return render(fit(layers,bb,canvas,target_box=(h,h),bg=bg)[0],canvas)
# launcher sources
sq(pinL,bbP,1024,720,'#FFFFFF').convert('RGB').save(f'{OUT}/icon/app_icon.png',optimize=True)
sq(pinL,bbP,1024,580).save(f'{OUT}/icon/app_icon_foreground.png',optimize=True)
Image.new('RGB',(1024,1024),(255,255,255)).save(f'{OUT}/icon/app_icon_background.png',optimize=True)
def white(im):
    a=np.asarray(im).copy();a[...,:3]=255;return Image.fromarray(a)
white(sq([('#FFFFFF',mono)],bbP,1024,580)).save(f'{OUT}/icon/app_icon_monochrome.png',optimize=True)
# notification: 24dp, art 22dp tall
for n,px in(('mdpi',24),('hdpi',36),('xhdpi',48),('xxhdpi',72),('xxxhdpi',96)):
    big=white(sq([('#FFFFFF',notif)],bbP,px*8,int(px*8*22/24)))
    white(big.resize((px,px),Image.LANCZOS)).save(f'{OUT}/notification/drawable-{n}/ic_notification.png',optimize=True)
# splash
sq(pinL,bbP,1152,750).save(f'{OUT}/splash/splash_mark.png',optimize=True)
# in-app, resolution aware: pin 44pt tall, full logo 160pt wide
def tight(layers,bb,w):
    x0,y0,x1,y1=bb;return render(crop_svg(layers,bb),w)
for sub,k in(('',1),('2.0x/',2),('3.0x/',3)):
    hp=44*k;wp=round(hp*(bbP[2]-bbP[0])/(bbP[3]-bbP[1]))
    b=tight(pinL,bbP,wp*6);b.resize((wp,hp),Image.LANCZOS).save(f'{OUT}/in_app/{sub}logo_pin.png',optimize=True)
    wf=160*k;hf=round(wf*(bbF[3]-bbF[1])/(bbF[2]-bbF[0]))
    b=tight(full,bbF,wf*4);b.resize((wf,hf),Image.LANCZOS).save(f'{OUT}/in_app/{sub}logo_full.png',optimize=True)
tight(full,bbF,2048).save(f'{OUT}/vector/logo_full_2048.png',optimize=True)
