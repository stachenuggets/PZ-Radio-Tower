import struct, io
def u32(f): return struct.unpack('<i', f.read(4))[0]
def rstr(f): n=u32(f); return f.read(n).decode('latin1')
def wstr(s): b=s.encode('latin1'); return struct.pack('<i',len(b))+b

def read_pack(path):
    f=io.BytesIO(open(path,'rb').read())
    assert f.read(4)==b'PZPK'
    ver=u32(f); npages=u32(f); pages=[]
    for _ in range(npages):
        name=rstr(f); n=u32(f); flag=u32(f); ents=[]
        for _ in range(n):
            ents.append((rstr(f),)+struct.unpack('<8i',f.read(32)))
        plen=u32(f); png=f.read(plen)
        pages.append(dict(name=name,flag=flag,ents=ents,png=png))
    rest=f.read()
    return ver,pages,rest
def write_pack(ver,pages):
    o=b'PZPK'+struct.pack('<ii',ver,len(pages))
    for p in pages:
        o+=wstr(p['name'])+struct.pack('<ii',len(p['ents']),p['flag'])
        for e in p['ents']: o+=wstr(e[0])+struct.pack('<8i',*e[1:])
        o+=struct.pack('<i',len(p['png']))+p['png']
    return o

def rnl(f):
    b=bytearray()
    while True:
        c=f.read(1)
        if c==b'\n': break
        b+=c
    return b.decode('latin1')
def read_tiles(path):
    f=io.BytesIO(open(path,'rb').read())
    assert f.read(4)==b'tdef'
    ver=u32(f); nsheets=u32(f); sheets=[]
    for _ in range(nsheets):
        name=rnl(f); img=rnl(f)
        cols,rows,one,ntiles=struct.unpack('<4i',f.read(16))
        tiles=[]
        for _ in range(ntiles):
            n=u32(f)
            props=[(rnl(f),rnl(f)) for _ in range(n)]
            tiles.append(props)
        sheets.append(dict(name=name,img=img,cols=cols,rows=rows,one=one,tiles=tiles))
    return ver,sheets,f.read()
def write_tiles(ver,sheets):
    o=b'tdef'+struct.pack('<ii',ver,len(sheets))
    for s in sheets:
        o+=(s['name']+'\n'+s['img']+'\n').encode('latin1')
        o+=struct.pack('<4i',s['cols'],s['rows'],s['one'],len(s['tiles']))
        for props in s['tiles']:
            o+=struct.pack('<i',len(props))
            for k,v in props: o+=(k+'\n'+v+'\n').encode('latin1')
    return o
