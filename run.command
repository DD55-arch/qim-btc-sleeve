#!/bin/bash
# run.command: start the Bitcoin Sleeve Lab on macOS (double-click, or: bash run.command).
# Finds Rscript (PATH, Homebrew, CRAN installer), runs run.R in this folder.
cd "$(dirname "$0")" || exit 1

RSCRIPT=""
if command -v Rscript >/dev/null 2>&1; then
  RSCRIPT="$(command -v Rscript)"
else
  for d in /usr/local/bin /opt/homebrew/bin /Library/Frameworks/R.framework/Resources/bin; do
    if [ -x "$d/Rscript" ]; then RSCRIPT="$d/Rscript"; break; fi
  done
fi

if [ -z "$RSCRIPT" ]; then
  echo ""
  echo "R was not found. Install R from https://cran.r-project.org and run this file again."
  echo "R не найден. Установите R с https://cran.r-project.org и запустите файл ещё раз."
  echo ""
  read -r -p "Press Enter to close." _
  exit 1
fi

echo "Using R: $RSCRIPT"
echo "Starting the Bitcoin Sleeve Lab at http://127.0.0.1:8000 ..."
echo "Press Ctrl+C here to stop it."
echo ""
"$RSCRIPT" run.R
