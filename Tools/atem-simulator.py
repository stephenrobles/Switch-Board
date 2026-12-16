#!/usr/bin/env python3
"""A stand-in ATEM Mini Pro for development: speaks the ATEM protocol on UDP 9910, starts from the
state in Switch BoardTests/Fixtures/atem-mini-pro.json and carries out the common commands.

Usage:  Tools/atem-simulator.py [--port 9910] [--drop 10] [--quiet]
        then connect Switch Board to 127.0.0.1
  --drop N   loses N% of packets in each direction, to exercise resending
Every command received is printed, so this also shows what a button or shortcut sends.
"""
import argparse, json, os, random, socket, struct, sys, time

parser = argparse.ArgumentParser()
parser.add_argument("--port", type=int, default=9910)
parser.add_argument("--drop", type=int, default=0)
parser.add_argument("--quiet", action="store_true")
args = parser.parse_args()

here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "..", "Switch BoardTests", "Fixtures", "atem-mini-pro.json")) as f:
    state = [[c["name"], bytearray.fromhex(c["hex"])] for c in json.load(f)]

ACK_REQUEST, HELLO, RESEND, ACK = 0x01, 0x02, 0x04, 0x10
LIMIT = 1 << 15
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("127.0.0.1", args.port))
sock.setblocking(False)
clients = {}


def u16(b, o=0): return b[o] << 8 | b[o + 1]
def p16(v): return struct.pack(">H", v & 0xFFFF)
def log(*a):
    if not args.quiet: print(*a, flush=True)


class Client:
    def __init__(self, addr, session):
        self.addr, self.session = addr, session
        self.next_id, self.last_in, self.heard = 1, 0, time.time()
        self.inflight, self.levels, self.early = [], False, {}

    def raw(self, flags, body=b"", ack=0, pid=0):
        packet = p16(flags << 11 | (12 + len(body))) + p16(self.session) + p16(ack) + b"\0\0\0\0" + p16(pid) + body
        if random.randrange(100) >= args.drop: sock.sendto(packet, self.addr)

    def send(self, commands):
        body = b""
        for name, payload in commands:
            block = p16(len(payload) + 8) + b"\0\0" + name.encode() + bytes(payload)
            if body and len(body) + len(block) > 1380:
                self.reliable(body); body = b""
            body += block
        self.reliable(body)

    def reliable(self, body):
        pid = self.next_id
        self.next_id = (pid + 1) % LIMIT
        self.inflight.append([pid, body, time.time()])
        self.raw(ACK_REQUEST, body, pid=pid)


def broadcast(*commands):
    for c in clients.values(): c.send(commands)


def find(name, match=lambda p: True):
    for n, p in state:
        if n == name and match(p): return p
    return None


def edit(name, changes, match=lambda p: True):
    """Writes {offset: bytes} into a state message and tells everyone about it."""
    p = find(name, match)
    if p is None: return
    for offset, value in changes.items(): p[offset:offset + len(value)] = value
    broadcast((name, p))


auto = None       # (start, seconds, kind)
started = {}


def swap(bring_keys=True):
    program, preview = find("PrgI"), find("PrvI")
    selection = find("TrSS")[4]
    if selection & 1:
        a, b = bytes(program[2:4]), bytes(preview[2:4])
        edit("PrgI", {2: b}); edit("PrvI", {2: a})
    if selection & 2: edit("KeOn", {2: bytes([not find("KeOn")[2]])})
    for p in [p for n, p in state if n == "DskP" and p[1]]:
        edit("DskS", {1: bytes([not find("DskS")[1]])})


def handle(client, name, p):
    global auto
    log(name, p.hex())
    key1 = lambda q: q[1] == p[1]
    if name == "CPgI": edit("PrgI", {2: p[2:4]})
    elif name == "CPvI": edit("PrvI", {2: p[2:4]})
    elif name == "DCut": swap()
    elif name == "DAut":
        style = find("TrSS")[3]
        rate = find(["TMxP", "TDpP", "TWpP", "TDvP"][min(style, 3)])[1]
        auto = (time.time(), rate / 30, "mix")
    elif name == "FtbA": auto = (time.time(), find("FtbP")[1] / 30, "ftb")
    elif name == "FtbC": edit("FtbP", {1: p[2:3]})
    elif name == "CTTp":
        if p[0] & 1: edit("TrSS", {2: p[2:3], 3: p[2:3]})
        if p[0] & 2: edit("TrSS", {4: p[3:4]})
    elif name == "CTPr": edit("TrPr", {1: p[1:2]})
    elif name == "CTPs":
        position = u16(p, 2)
        if position >= 10000:
            swap(); edit("TrPs", {1: b"\0", 4: p16(0)})
        else: edit("TrPs", {1: bytes([position > 0]), 4: p16(position)})
    elif name == "CTMx": edit("TMxP", {1: p[1:2]})
    elif name == "CTDp":
        if p[0] & 1: edit("TDpP", {1: p[2:3]})
        if p[0] & 2: edit("TDpP", {2: p[4:6]})
    elif name == "CTWp":
        flags = u16(p)
        if flags & 1: edit("TWpP", {1: p[3:4]})
        if flags & 2: edit("TWpP", {2: p[4:5]})
        if flags & 0x100: edit("TWpP", {16: p[18:19]})
        if flags & 0x200: edit("TWpP", {17: p[19:20]})
    elif name == "CTDv":
        flags = u16(p)
        if flags & 1: edit("TDvP", {1: p[3:4]})
        if flags & 4: edit("TDvP", {3: p[5:6]})
        if flags & 0x400: edit("TDvP", {15: p[17:18]})
        if flags & 0x800: edit("TDvP", {16: p[18:19]})
    elif name == "CKOn": edit("KeOn", {2: p[2:3]})
    elif name == "CKeF": edit("KeBP", {6: p[2:4]})
    elif name == "CKeC": edit("KeBP", {8: p[2:4]})
    elif name == "CKTp":
        if p[0] & 1: edit("KeBP", {2: p[3:4]})
        if p[0] & 2: edit("KeBP", {5: p[4:5]})
    elif name == "CKLm":
        if p[0] & 8: edit("KeLm", {8: p[8:9]})
    elif name == "CKDV":
        flags = int.from_bytes(p[0:4], "big")
        for bit, source, target, size in [(1, 8, 4, 4), (2, 12, 8, 4), (4, 16, 12, 4), (8, 20, 16, 4), (0x20, 28, 24, 1), (0x40, 29, 25, 1)]:
            if flags & bit: edit("KeDV", {target: p[source:source + size]})
    elif name == "CDsL": edit("DskS", {1: p[1:2]})
    elif name == "DDsA": edit("DskS", {1: bytes([not find("DskS")[1]])})
    elif name == "CDsT": edit("DskP", {1: p[1:2]})
    elif name == "CDsR": edit("DskP", {2: p[1:2]})
    elif name == "CDsF": edit("DskB", {2: p[2:4]})
    elif name == "CDsC": edit("DskB", {4: p[2:4]})
    elif name == "CDsG":
        if p[0] & 8: edit("DskP", {8: p[8:9]})
    elif name == "CAuS": edit("AuxS", {2: p[2:4]}, lambda q: q[0] == p[1])
    elif name == "MPSS": edit("MPCE", {2: p[3:4]})
    elif name == "StrR":
        started["stream"] = time.time()
        edit("StRS", {0: p16(4 if p[0] else 1)})
        edit("SRSS", {0: struct.pack(">I", 6000000 if p[0] else 0)})
    elif name == "RcTM":
        started["record"] = time.time()
        edit("RTMS", {0: p16(3 if p[0] else 2), 4: struct.pack(">I", 7200)})
    elif name in ("SRDR", "RMDR"):
        target, kind = (("SRST", "stream") if name == "SRDR" else ("RTMR", "record"))
        seconds = int(time.time() - started.get(kind, time.time()))
        edit(target, {0: bytes([seconds // 3600, seconds // 60 % 60, seconds % 60, 0])})
    elif name == "MAct":
        index, action = u16(p), p[2]
        if action == 0: edit("MRPr", {0: b"\1", 2: p16(index)})
        if action == 1: edit("MRPr", {0: b"\0", 2: p16(0xFFFF)})
        if action == 2: edit("MRcS", {0: b"\0", 2: p16(0xFFFF)})
    elif name == "MSRc":
        edit("MRcS", {0: b"\1", 2: p[0:2]})
        label = bytes(p[6:6 + u16(p, 2)])
        slot = find("MPrp", lambda q: u16(q) == u16(p))
        slot[2] = 1; slot[4:6] = p16(len(label)); slot[6:8] = p16(0); slot[8:] = label.ljust((len(label) + 3) // 4 * 4, b"\0")
        broadcast(("MPrp", slot))
    elif name == "MRCP": edit("MRPr", {1: p[1:2]})
    elif name == "CFSP":
        flags = u16(p)
        same = lambda q: q[0:2] == p[2:4] and q[8:16] == p[8:16]
        if flags & 8: edit("FASP", {29: p[26:27]}, same)
        if flags & 0x80: edit("FASP", {44: p[40:44]}, same)
        if flags & 0x100: edit("FASP", {49: p[44:45]}, same)
    elif name in ("CICP", "CILP", "CIXP"):
        edit({"CICP": "AICP", "CILP": "AILP", "CIXP": "AIXP"}[name], {16: p[16:17]}, lambda q: q[0:2] == p[2:4] and q[8:16] == p[8:16])
    elif name == "CFMP":
        if p[0] & 1: edit("FAMP", {1: p[1:2]})
        if p[0] & 8: edit("FAMP", {12: p[12:16]})
        if p[0] & 16: edit("FAMP", {16: p[16:17]})
    elif name == "CMCP": edit("MOCP", {0: p[1:2]})
    elif name == "CMLP": edit("AMLP", {0: p[1:2]})
    elif name == "CMPP": edit("FMPP", {0: p[1:2]})
    elif name == "CClV": edit("ColV", {2: p[2:8]}, lambda q: q[0] == p[1])
    elif name == "CMvP": edit("MvPr", {2: p[3:4]})
    elif name == "VuMS": edit("VuMC", {2: p[2:3]}, key1)
    elif name == "SaMw": edit("SaMw", {2: p[2:3]}, key1)
    elif name == "CVdM": edit("VidM", {0: p[0:1]})
    elif name == "SFLN": client.levels = bool(p[0])
    elif name == "CCmd": broadcast(("CCdP", p))
    broadcast(("Time", bytes(8)))


def packet(data, addr):
    if len(data) < 12 or random.randrange(100) < args.drop: return
    flags, pid, ack = data[0] >> 3, u16(data, 10), u16(data, 4)
    if flags & HELLO:
        session = random.randrange(0x8000, 0xFFFF)
        clients[addr] = Client(addr, session)
        log("hello from", addr)
        clients[addr].raw(HELLO, bytes([2, 0, 0, 0, 0, 0, 0, 0]))
        return
    client = clients.get(addr)
    if not client: return
    client.heard = time.time()
    if flags & ACK:
        if pid == 0 and ack == 0 and not client.inflight and client.next_id == 1:
            client.send([(n, bytes(p)) for n, p in state])
            return
        client.inflight = [i for i in client.inflight if (ack - i[0] + 2 * LIMIT) % LIMIT >= LIMIT // 2]
    if flags & ACK_REQUEST:
        client.early[pid] = data[12:]
        while (client.last_in + 1) % LIMIT in client.early:
            client.last_in = (client.last_in + 1) % LIMIT
            body = client.early.pop(client.last_in)
            while len(body) >= 8 and u16(body) >= 8:
                handle(client, body[4:8].decode(), bytearray(body[8:u16(body)])); body = body[u16(body):]
        client.raw(ACK, ack=client.last_in)


print(f"Simulated ATEM Mini Pro on 127.0.0.1:{args.port}", flush=True)
last_ping = last_levels = 0
while True:
    now = time.time()
    try:
        while True: packet(*sock.recvfrom(2048))
    except (BlockingIOError, ConnectionError): pass
    for addr, c in list(clients.items()):
        if now - c.heard > 5: log("lost", addr); del clients[addr]; continue
        for item in c.inflight:
            if now - item[2] > 0.1: item[2] = now; c.raw(ACK_REQUEST | RESEND, item[1], pid=item[0])
    if now - last_ping > 0.5:
        last_ping = now
        for c in clients.values(): c.reliable(b"")
    if now - last_levels > 0.1:
        last_levels = now
        for c in clients.values():
            if not c.levels: continue
            out = []
            for p in [p for n, p in state if n == "FASP"]:
                level = random.randrange(-3000, -600) if p[49] != 1 else -10000
                out.append(("FMLv", bytes(p[8:16]) + bytes(p[0:2]) + bytes(22) + struct.pack(">hhhh", level, level - 200, -600, -600) + bytes(8)))
            level = random.randrange(-2400, -600)
            c.send(out + [("FDLv", bytes(20) + struct.pack(">hhhh", level, level - 100, -600, -600) + bytes(8))])
    if auto:
        start, seconds, kind = auto
        progress = (now - start) / max(seconds, 0.03)
        if kind == "ftb":
            if progress >= 1:
                auto = None; edit("FtbS", {1: bytes([not find("FtbS")[1]]), 2: b"\0"})
            elif not find("FtbS")[2]: edit("FtbS", {2: b"\1"})
        elif progress >= 1:
            auto = None; swap(); edit("TrPs", {1: b"\0", 4: p16(0)})
        else: edit("TrPs", {1: b"\1", 4: p16(int(progress * 10000))})
    time.sleep(0.02)
