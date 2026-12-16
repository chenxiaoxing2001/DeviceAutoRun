import sys,struct,pathlib
b=pathlib.Path(sys.argv[1]).read_bytes()
base=b.find(b'H+\x00\x04')-1024
num=lambda p,n=4:int.from_bytes(b[p:p+n],'big')
block=num(base+1064)
def fork(p):
 size=num(p,8)
 return b''.join(b[base+num(i)*block:base+(num(i)+num(i+4))*block] for i in range(p+16,p+80,8))[:size]
start=base+num(base+1024+272+16)*block
ns=num(start+32,2)
i=num(start+24)
while i:
 n=start+i*ns
 for j in range(num(n+10,2)):
  p=n+num(n+ns-2*j-2,2)
  q=p+2+num(p,2)
  name=b[p+8:q].decode('utf-16be')
  if num(q,2)==1:print('dir',name)
  if num(q,2)==2:
   data=fork(q+88)
   print(name,len(data),data[:20])
   if name in ['.DS_Store','.background.png','Auto','Info.plist','使用说明.txt','使用说明.md','CodeResources','Auto.icns','DefaultRules.json']:
    pathlib.Path(sys.argv[2],name).write_bytes(data)
 i=num(n)
