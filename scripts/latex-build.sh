#!/bin/sh
# Texlab supplies its private temporary directory and the root TeX document.
# Keep all build artifacts, including the synchronized preview PDF, in /tmp.
set -eu
aux=$1
source=$2
case "$source" in
  /*) ;;
  *) source="$PWD/$source" ;;
esac
name=${source##*/}
pdf=${name%.*}.pdf
latexmk -pdf -interaction=nonstopmode -synctex=1 "-outdir=$aux" "$source"
# Publish only on a successful build; preserve the previous PDF on errors.
cp "$aux/$pdf" "${source%/*}/$pdf"
