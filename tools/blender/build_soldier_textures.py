"""Puts the pictures of one Rocketbox soldier into one, and marks in a second,
small one where the uniform is. The uniform is grey there; the game multiplies it with the colour a player chose.

Usage: python -I tools/blender/build_soldier_textures.py <download folder> <assets/soldiers>   (needs pillow, numpy)
"""
import sys,glob,os,json
import numpy as np
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
D,O=sys.argv[1:3]
S=2048
BOX={'body':(0,0,1024,2048),'head':(1024,0,1024,1024),'helmet':(1024,1024,512,1024),'equipment':(1536,1024,512,1024)}
NAMES=['Military_Female_01','Military_Female_02']+[f'Military_Male_0{i}' for i in range(1,7)]
def one(n):
    d=f'{D}/people/{n}/'
    col=Image.new('RGB',(S,S),(90,90,85));mask=Image.new('L',(S,S),0);nor=Image.new('RGB',(S,S),(128,128,255))
    for part,(x,y,w,h) in BOX.items():
        c=[f for f in glob.glob(d+f'*_{part}_color*.tga')]
        if not c: continue
        i=Image.open(c[0]).convert('RGB'); k=glob.glob(d+f'*_{part}_normal.tga');k=Image.open(k[0]).convert('RGB') if k else None
        if part=='equipment': i=i.crop((i.width//2,0,i.width,i.height));k=k and k.crop((k.width//2,0,k.width,k.height))
        a=np.asarray(i.resize((w,h),Image.LANCZOS),float)/255
        if (part!='head' or 'acu' in c[0]):
            mx=a.max(2);mn=a.min(2);s=(mx-mn)/np.maximum(mx,.02)
            m=np.clip(1-(s-.24)/.12,0,1)
            l=(a@[.3,.59,.11])
            r=np.clip((l[...,None]-.5)*1.15+.5,0,1)*np.ones(3)
            a=a*(1-m[...,None])+r*m[...,None]
            mask.paste(Image.fromarray((m*255).astype('uint8')),(x,y))
        col.paste(Image.fromarray((np.clip(a,0,1)*255).astype('uint8')),(x,y))
        if k: nor.paste(k.resize((w,h),Image.LANCZOS),(x,y))
    k=n.replace('Military_','').lower()
    col.save(f'{O}/{k}_color.png');mask.resize((512,512),Image.LANCZOS).save(f'{O}/{k}_uniform.png')
    if glob.glob(d+'*_normal.tga'): nor.resize((1024,1024),Image.LANCZOS).save(f'{O}/{k}_normal.png');return k
if __name__=='__main__':
    with ProcessPoolExecutor(4) as p: print(list(p.map(one,NAMES)))
