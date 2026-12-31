"""run-script.py SECONDS BYTES SCRIPT: the output of a script, and a last line when it failed, was stopped or wrote more than that.
It is over when the script is: a program that the script started and left running keeps the pipe open for hours."""
import os, select, subprocess, sys, time

limit, most, script = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
p = subprocess.Popen(["timeout", "-k", "2", str(limit), script], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
pipe, got, ended = p.stdout.fileno(), b"", 0
while len(got) <= most:
    if not ended and p.poll() is not None:
        ended = time.monotonic()
    if ended and time.monotonic() - ended > 0.3:  # what it wrote is in the pipe already
        break
    if select.select([pipe], [], [], 0.05)[0]:
        data = os.read(pipe, 65536)
        if not data:
            break
        got += data
p.stdout.close()  # a script that never stops writing ends here
code = p.wait()
text = got[:most].decode("utf-8", "ignore" if len(got) > most else "replace")
if len(got) > most:
    text += "\n… There is more: only the beginning is here.\n"
if code in (124, 137, -9):
    text += f"\nStopped: it took longer than {limit} seconds.\n"
elif code not in (0, 141, -13):
    text += f"\nIt failed (code {code}).\n"
sys.stdout.buffer.write(text.encode("utf-8", "replace"))
