"""Prints the MiB that deleting a directory's files would free: the blocks no clone shares (ATTR_CMNEXT_PRIVATESIZE)."""
import ctypes
import os
import struct
import sys

libc = ctypes.CDLL(None, use_errno=True)
total = 0
for folder, _, names in os.walk(sys.argv[1]):
    for name in names:
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            continue
        wanted = struct.pack("HHIIIII", 5, 0, 0, 0, 0, 0, 0x8)
        buffer = ctypes.create_string_buffer(64)
        if libc.getattrlist(os.fsencode(path), wanted, buffer, 64, 0x20) != 0:
            sys.exit(f"{path}: {os.strerror(ctypes.get_errno())}")
        total += struct.unpack_from("q", buffer.raw, 4)[0]
print(round(total / 2**20))
