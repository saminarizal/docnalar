import io, sys, random, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
F='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
W,H=2480,3508
rng=np.random.default_rng(1); random.seed(1)
kata='surat keterangan ini dibuat untuk memenuhi syarat pengajuan kredit rumah oleh pemohon yang namanya tercantum pada dokumen berikut sesuai data asli tanpa perubahan'.split()
def noisy(im,s):
    a=np.asarray(im,np.float32); return Image.fromarray(np.clip(a+rng.normal(0,s,a.shape[:2])[...,None],0,255).astype('uint8'))
def scan(n):
    im=Image.new('RGB',(W,H),(246,244,238)); d=ImageDraw.Draw(im); f=ImageFont.truetype(F,46); y=300
    while y<3150:
        t=''
        while d.textlength(t,f)<1800: t+=random.choice(kata)+' '
        d.text((280,y),t,(35,35,40),f); y+=78
    d.ellipse((1700,2900,2050,3250),outline=(60,60,170),width=10)
    return noisy(im.filter(ImageFilter.GaussianBlur(1)),5)
def foto(n):
    a=sum(np.asarray(Image.fromarray((rng.random((H//s+1,W//s+1,3))*255).astype('uint8')).resize((W,H),Image.BICUBIC),np.float32)*w for s,w in((900,.45),(250,.27),(60,.16),(14,.12)))
    return noisy(Image.fromarray(a.astype('uint8')),4)
def make(name,fn,n,total=30*1048576):
    ims=[fn(i) for i in range(n)]; lo,hi=30,100
    def size(im,q): b=io.BytesIO(); im.save(b,'JPEG',quality=q); return b.tell()
    while hi-lo>1:
        m=(lo+hi)//2
        if size(ims[0],m)*n<total: lo=m
        else: hi=m
    ims[0].save(name,save_all=True,append_images=ims[1:],quality=lo,resolution=300)
    print(name,n,'q',lo)
make('u-scan-teks-15hal.pdf',scan,15); make('u-scan-teks-30hal.pdf',scan,30); make('u-foto-penuh-10hal.pdf',foto,10)
