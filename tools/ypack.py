# ypack.py <file> <out>: YMODEM packets, 1029 bytes each: header, data..., empty header
import sys, os, binascii
d=open(sys.argv[1],'rb').read(); out=open(sys.argv[2],'wb')
def pk(n,b): b=b.ljust(1024,b'\0' if n==0 else b'\x1a'); out.write(bytes([2,n&255,255-(n&255)])+b+binascii.crc_hqx(b,0).to_bytes(2,'big'))
pk(0,os.path.basename(sys.argv[1]).encode()+b'\0'+str(len(d)).encode()+b' ')
n=0
for i in range(0,len(d),1024): n+=1; pk(n,d[i:i+1024])
pk(0,b''); print(len(d),'bytes',n,'packets crc32 %08x'%binascii.crc32(d))
