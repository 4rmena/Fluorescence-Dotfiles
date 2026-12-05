# Print the current cursor row (queries the terminal)
cursor_row() {
  local old pos
  old=$(stty -g < /dev/tty)
  stty raw -echo min 0 time 10 < /dev/tty
  printf '\e[6n' > /dev/tty
  IFS= read -r -d R pos < /dev/tty
  stty "$old" < /dev/tty
  pos=${pos#*\[}
  print -r -- "${pos%%;*}"
}

ff() {
  local i bottom
  for i in {1..10}; do echo; done
  bottom=$(cursor_row) || return 1

  kitten icat --stdin=no --transfer-mode=memory --scale-up --z-index=-1 --place 30x23@0x2 ~/Downloads/neveragain.png

  fastfetch --logo none --pipe true \
    | env LC_ALL=C sed -E 's/[^ -~]//g; s/^ +//' \
    | grep -v '^$' \
    | magick -background none -fill '#d8d8d8' -font ~/.local/share/fonts/PinyonScript/PinyonScript-Regular.ttf -pointsize 25 -interline-spacing 0 label:@- -trim +repage -bordercolor none -border 8 png:- \
    | kitten icat --stdin=yes --transfer-mode=memory --z-index=0 --align left --place 80x10@33x3

  printf '\e[%d;1H' $bottom
}