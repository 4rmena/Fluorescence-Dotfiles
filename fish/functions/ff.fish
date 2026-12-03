function ff
    for i in (seq 10); echo; end
    set -l bottom (cursor_row); or return 1

    kitten icat --stdin=no --transfer-mode=memory --scale-up --z-index=-1 --place 30x23@0x1 ~/Downloads/neveragain.png

    fastfetch --logo none --pipe true \
        | env LC_ALL=C sed -E 's/[^ -~]//g; s/^ +//' \
        | grep -v '^$' \
        | magick -background none -fill '#d8d8d8' -font ~/.local/share/fonts/PinyonScript/PinyonScript-Regular.ttf -pointsize 24 -interline-spacing -2 label:@- -trim +repage -bordercolor none -border 8 png:- \
        | kitten icat --stdin=yes --transfer-mode=memory --z-index=0 --align left --place 80x10@33x2

    printf '\e[%d;1H' $bottom
end