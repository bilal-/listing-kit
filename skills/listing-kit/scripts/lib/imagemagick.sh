# shellcheck shell=bash
# Set IM to the ImageMagick 7 or 6 conversion command.
im_resolve(){
  [ -z "${LK_NO_IMAGEMAGICK:-}" ] || return 1
  if command -v magick >/dev/null 2>&1; then
    IM=(magick)
    return 0
  fi
  IM=(convert)
  command -v convert >/dev/null 2>&1
}

im_channels(){
  if [ "$1" = on ]; then
    CHANNELS=(-alpha on)
  else
    CHANNELS=(-background white -alpha remove -alpha off)
  fi
}
