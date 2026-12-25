"""Local .pklg decoder. Only export an explicitly selected, verified toy session."""
import argparse
import struct
from collections import defaultdict
from pathlib import Path

def records(stream):
    endian = None
    while True:
        head = stream.read(12)
        if not head:
            return
        if len(head) < 12:
            raise ValueError('文件末尾不完整')
        if not endian:
            candidates = [e for e in ('>', '<')
                          if 9 <= struct.unpack_from(e+'I',head)[0] <= 1048576
                          and struct.unpack_from(e+'I',head,8)[0] < 1000000]
            if not candidates:
                raise ValueError('不是支持的 PacketLogger 格式')
            endian = min(candidates, key=lambda e: struct.unpack_from(e+'I',head)[0])
        length, sec, us = struct.unpack(endian+'III', head)
        if not 9 <= length <= 1048576:
            raise ValueError('异常记录长度')
        data = stream.read(length-8)
        if len(data) != length-8:
            raise ValueError('记录不完整')
        yield sec*1000000+us, data[0], data[1:]

def u16(p, offset):
    return int.from_bytes(p[offset:offset+2], 'little')

def sessions(stream):
    # Keep connection generations separate: a controller may reuse a handle.
    gen = defaultdict(int)
    clients = {}
    partial = {}
    for stamp, kind, data in records(stream):
        if kind == 1 and len(data) >= 5 and data[0] == 5:
            gen[u16(data,3)&4095] += 1
            continue
        if kind == 1 and len(data) >= 6 and data[0] == 62 and data[2] in (1,10,41) and data[3] == 0:
            gen[u16(data,4)&4095] += 1
            continue
        if kind not in (2,3) or len(data)<4 or len(data)!=4+u16(data,2):
            continue
        h = u16(data,0)&4095
        key = h,gen[h]
        part = key,kind
        if (u16(data,0)>>12)&3 == 1:
            if part not in partial:
                continue
            buf = partial.pop(part)+data[4:]
        else:
            partial.pop(part,None)
            buf = data[4:]
        if len(buf)<4 or u16(buf,2)!=4:
            continue
        if len(buf)<u16(buf,0)+4:
            partial[part] = buf
            continue
        if len(buf)!=u16(buf,0)+4 or len(buf)<5:
            continue
        att = buf[4:]
        c = clients.setdefault(key,{'services':[], 'chars':{}, 'frames':[], 'request':None})
        if kind==2 and len(att)==7 and att[0] in (8,16):
            c['request'] = (att[0],u16(att,5))
        if kind==3 and att[0]==1:
            c['request'] = None
        if kind==3 and len(att)>=2 and att[0] in (9,17):
            size = att[1]
            req = c['request']
            c['request'] = None
            if size==0 or (len(att)-2)%size:
                continue
            for start in range(2,len(att),size):
                p = att[start:start+size]
                if req==(16,0x2800) and att[0]==17 and size==6 and u16(p,4)==0xfff0:
                    c['services'].append((u16(p,0),u16(p,2)))
                if req==(8,0x2803) and att[0]==9 and size==7:
                    uuid = u16(p,5)
                    if uuid in (0xfff1,0xfff2):
                        c['chars'][uuid] = (u16(p,3),p[2])
        if len(att)>=3 and ((kind==2 and att[0] in (18,82)) or (kind==3 and att[0] in (27,29))):
            c['frames'].append((stamp, kind, u16(att,1), att[3:]))
    for c in clients.values():
        r,rp = c['chars'].get(0xfff1,(0,0))
        w,wp = c['chars'].get(0xfff2,(0,0))
        if not (r and w and r!=w and rp&18==18 and wp&8):
            continue
        if not any(lo<r<=hi and lo<w<=hi for lo,hi in c['services']):
            continue
        yield [(t,'FFF2' if k==2 else 'FFF1',v) for t,k,a,v in c['frames']
               if (k==2 and a==w) or (k==3 and a==r)]

if __name__=='__main__':
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('file',type=Path)
    ap.add_argument('--session',type=int,help='仅在确认是你的车后选择对应会话')
    args = ap.parse_args()
    with args.file.open('rb') as f:
        found = list(sessions(f))
    if not found:
        ap.exit(1,'没有完整匹配的服务发现记录。可能是 iOS 缓存了特征；请在 PacketLogger 里确认对应的连接和句柄。\n')
    if args.session is None:
        for i,frames in enumerate(found,1):
            print('候选',i,'写入次数',sum(k=='FFF2' for _,k,_ in frames),'通知次数',sum(k=='FFF1' for _,k,_ in frames))
    elif 1<=args.session<=len(found):
        frames = found[args.session-1]
        print('elapsed_ms,channel,hex')
        for t,k,v in frames:
            print(f'{(t-frames[0][0])/1000:.3f},{k},{v.hex()}')
    else:
        ap.error('不存在该会话')
