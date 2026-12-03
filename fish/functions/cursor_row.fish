function cursor_row
    python3 -c '
import os,re,termios,tty
fd=os.open("/dev/tty",os.O_RDWR)
old=termios.tcgetattr(fd)
tty.setcbreak(fd)
os.write(fd,b"\x1b[6n")
b=b""
while not b.endswith(b"R"): b+=os.read(fd,1)
termios.tcsetattr(fd,termios.TCSADRAIN,old)
print(re.search(rb"\[(\d+);",b).group(1).decode())'
end
