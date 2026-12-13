import struct,zlib,math,os
os.makedirs('Auto.iconset',exist_ok=True)
def chunk(k,b):
 return struct.pack('>I',len(b))+k+b+struct.pack('>I',zlib.crc32(k+b))
for size in [16,32,128,256,512]:
 for scale in [1,2]:
  n=size*scale
  data=bytearray()
  for j in range(n):
   data.append(0)
   for i in range(n):
    x,y=(i+.5)/n-.5,(j+.5)/n-.5
    d=math.hypot(max(abs(x)-.22,0),max(abs(y)-.22,0))
    a=int(255*min(1,max(0,(.225-d)*n+.5)))
    white=.259<math.hypot(x,y)<.296 or (abs(y)<.21 and ((-.14-.7*y<x<.045-.25*y and y<.015) or (-.045-.25*y<x<.14-.7*y and y>-.015)))
    data.extend((255,255,255,a) if white else (int(43+40*y),int(142-134*y+35*x),249,a))
  open('Auto.iconset/icon_%dx%d%s.png'%(size,size,'@2x' if scale==2 else ''),'wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',n,n,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(data))+chunk(b'IEND',b''))
body=b''
for tag,f in zip('icp4 icp5 ic07 ic08 ic09 ic10 ic11 ic12 ic13 ic14'.split(),['16x16','32x32','128x128','256x256','512x512','512x512@2x','16x16@2x','32x32@2x','128x128@2x','256x256@2x']):
 b=open('Auto.iconset/icon_'+f+'.png','rb').read()
 body+=tag.encode()+struct.pack('>I',len(b)+8)+b
open('自动运行.app/Contents/Resources/Auto.icns','wb').write(b'icns'+struct.pack('>I',len(body)+8)+body)
