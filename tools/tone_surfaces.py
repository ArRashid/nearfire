"""Makes photographed colours calmer, always from the untouched downloads.

Usage: python tools/tone_surfaces.py <assets folder> <folder with the originals>
The first run copies the originals there. Name -> saturation, brightness, (r, g, b) in linear light.
"""
import os,shutil,sys
import numpy as np
from PIL import Image
A, K = (folder.rstrip('/') + '/' for folder in sys.argv[1:3])
T={'world/flats_modular_urban_apartments_facade_plaster_diff_1k.jpg':(.55,.95,(1,1,1)),'world/boulder_namaqualand_boulder_02_diff_1k.jpg':(.6,1.0,(1,1,1)),'world/fort_modular_fort_01_wall_diff_1k.jpg':(.75,.95,(1,1,1)),'surfaces/sand.jpg':(.75,.92,(1,1,1)),'surfaces/sandstone.jpg':(.75,.95,(1,1,1)),'surfaces/pavement.jpg':(.65,.95,(1,1,1)),'surfaces/plants_leaves.png':(.85,1.0,(1.22,1.0,.72)),'surfaces/grass.jpg':(.62,.80,(.93,1.0,.95)),'surfaces/dirt.jpg':(.68,.78,(1.0,.97,1.02)),'surfaces/roof.jpg':(.60,.88,(.92,1.0,1.1)),
'surfaces/cliff.jpg':(.55,1.0,(.97,1.0,1.02)),'surfaces/brick.jpg':(.78,.9,(1,1,1)),'surfaces/cobble.jpg':(.7,.9,(1,1,1)),'surfaces/gravel.jpg':(.75,.85,(1,1,1))}
import glob
for f in glob.glob(A+'world/rock_c*.jpg')+glob.glob(A+'world/cliff_*.jpg'):
    if 'nor_gl' in f or 'normal' in f or 'rough' in f or 'arm' in f or 'metal' in f: continue
    T['world/'+os.path.basename(f)]=(.5,1.7 if 'rock_c' in f else .95,(.97,1.0,1.03))
os.makedirs(K,exist_ok=True)
lin=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
srgb=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,1e-9)**(1/2.4)-.055)
for n,(s,b,t) in T.items():
    k=K+n.replace('/','_')
    if not os.path.exists(k): shutil.copy2(A+n,k)
    im=Image.open(k); c=lin(np.asarray(im.convert('RGB'))/255.)
    y=(c@np.array([.2126,.7152,.0722]))[...,None]
    c=np.clip((y+(c-y)*s)*b*np.array(t),0,1)
    o=(srgb(c)*255+.5).astype('uint8'); r=Image.fromarray(o)
    if n.endswith('png'): r.putalpha(im.getchannel('A')); r.save(A+n)
    else: r.save(A+n,quality=93,subsampling=0); print(n,o.reshape(-1,3).mean(0).astype(int))
