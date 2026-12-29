"""Runs a command with descriptor 3 connected to a network with nobody on it.

`tart run --net-fd=3` gives the VM a network card whose frames go to the other end of this socket pair, which nothing reads.
So the VM has no network, whatever its root user does, and the host needs no root helper (Softnet needs one). `tart exec` still
works: it goes over virtio-vsock. Usage: python3 -I no-network.py tart run --net-fd=3 ... <vm>
"""
import os
import socket
import sys

card, nobody = socket.socketpair(socket.AF_UNIX, socket.SOCK_DGRAM)
# Above 4 first, so that neither end is overwritten while the other is put in place.
card, nobody = os.dup(card.fileno()), os.dup(nobody.fileno())
high = [os.dup2(end, 10 + index, inheritable=False) for index, end in enumerate((card, nobody))]
os.dup2(high[0], 3)
os.dup2(high[1], 4)  # Kept open: a closed peer would be an error, not a silent network.
os.execvp(sys.argv[1], sys.argv[1:])
