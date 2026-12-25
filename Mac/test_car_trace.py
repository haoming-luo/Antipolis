import io
import struct
import unittest
from car_trace import sessions

def sample(order):
    parts = []
    def record(kind,data):
        parts.append(struct.pack(order+'IIIB',9+len(data),100,len(parts),kind)+data)
    def acl(handle,kind,hexdata,split=False):
        data = bytes.fromhex(hexdata)
        blob = struct.pack('<HH',len(data),4)+data
        if split:
            record(kind,struct.pack('<HH',handle,6)+blob[:6])
            record(kind,struct.pack('<HH',handle|4096,len(blob)-6)+blob[6:])
        else:
            record(kind,struct.pack('<HH',handle,len(blob))+blob)
    acl(7,2,'10 0100 ffff 0028')
    acl(7,3,'11 06 0100 0f00 f0ff')
    acl(7,2,'08 0100 0f00 0328')
    acl(7,3,'09 07 0200 12 0300 f1ff 0500 08 0600 f2ff',True)
    acl(4,2,'12 0600 1122')
    acl(7,2,'12 0700 2233')
    acl(7,2,'12 0600 3344')
    acl(7,3,'1b 0300 4455')
    record(1,bytes.fromhex('05 04 00 0700 13'))
    acl(7,2,'12 0600 5566')
    return b''.join(parts)

class Check(unittest.TestCase):
    def test_isolation(self):
        for order in ('<','>'):
            rows = list(sessions(io.BytesIO(sample(order))))
            self.assertEqual(len(rows),1)
            self.assertEqual([(k,v.hex()) for t,k,v in rows[0]],[('FFF2','3344'),('FFF1','4455')])
    def test_missing_service(self):
        self.assertEqual(list(sessions(io.BytesIO(sample('>').replace(bytes.fromhex('f0ff'),b'XX')))),[])
    def test_short_read(self):
        with self.assertRaises(ValueError):
            list(sessions(io.BytesIO(sample('>')[:-1])))

if __name__=='__main__':
    unittest.main()
