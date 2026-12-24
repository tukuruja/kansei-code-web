#!/bin/bash
# HTML → PDF（Chrome ヘッドレス）。引数なしで build/*_提案資料.html を全部変換
cd "$(dirname "$0")/build"
CH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
for f in ${@:-*_提案資料.html}; do
  out="${f%.html}.pdf"
  "$CH" --headless=new --disable-gpu --no-pdf-header-footer --print-to-pdf="$out" "file://$PWD/$f" 2>/dev/null
  echo "$out"
done
