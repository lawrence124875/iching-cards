#!/usr/bin/env bash
# 把私人 repo iching-content 的內容複製進 App 資產（只在 CI 執行）。
# ⚠️ 本 repo 公開、Actions 紀錄任何人都看得到：這裡只印數量，不印檔名或內容。
set -euo pipefail
src="${1:?用法：import_content.sh <iching-content 路徑>}"

# 語言資料夾：新增語言時加在這裡，並同步 build_android.yml 的 sparse-checkout 與 pubspec.yaml assets。
LANGS="zh-Hant en zh-Hans ja ko vi es pt-BR id th ar de fr it tr pl"
mkdir -p assets/cards
summary=""
n_lesson=0
n_meihua=0
n_cross=0
n_eastern=0
for lang in $LANGS; do
  mkdir -p "assets/content/$lang"
  n=0
  for f in "$src/$lang"/[0-9][0-9]-*.json; do
    [ -e "$f" ] || continue
    cp "$f" "assets/content/$lang/$(basename "$f" | cut -c1-2).json"
    n=$((n + 1))
  done
  # 學習課程（<語言>/lessons/NN.json → lesson-NN.json；放在同一資料夾，pubspec 與字型子集不必另列）
  for f in "$src/$lang"/lessons/[0-9][0-9].json; do
    [ -e "$f" ] || continue
    cp "$f" "assets/content/$lang/lesson-$(basename "$f")"
    n_lesson=$((n_lesson + 1))
  done
  # 梅花易數（<語言>/meihua/*.json → meihua-*.json；lessons/NN.json → meihua-lesson-NN.json）
  for f in "$src/$lang"/meihua/*.json; do
    [ -e "$f" ] || continue
    cp "$f" "assets/content/$lang/meihua-$(basename "$f")"
    n_meihua=$((n_meihua + 1))
  done
  for f in "$src/$lang"/meihua/lessons/[0-9][0-9].json; do
    [ -e "$f" ] || continue
    cp "$f" "assets/content/$lang/meihua-lesson-$(basename "$f")"
    n_meihua=$((n_meihua + 1))
  done
  # 雙卦交叉模板（<語言>/cross/templates.json → cross-templates.json；11 語）
  if [ -e "$src/$lang/cross/templates.json" ]; then
    cp "$src/$lang/cross/templates.json" "assets/content/$lang/cross-templates.json"
    n_cross=$((n_cross + 1))
  fi
  # 問事主題模板（<語言>/topics/templates.json → topic-templates.json；16 語）
  if [ -e "$src/$lang/topics/templates.json" ]; then
    cp "$src/$lang/topics/templates.json" "assets/content/$lang/topic-templates.json"
  fi
  # 東方命理（紫微／八字）模板與課程（<語言>/eastern/templates.json → eastern-templates.json；
  # lessons/ziwei-NN.json、bazi-NN.json → ziwei-lesson-NN.json、bazi-lesson-NN.json）
  if [ -e "$src/$lang/eastern/templates.json" ]; then
    cp "$src/$lang/eastern/templates.json" "assets/content/$lang/eastern-templates.json"
    n_eastern=$((n_eastern + 1))
  fi
  for kind in ziwei bazi; do
    for f in "$src/$lang"/eastern/lessons/$kind-[0-9][0-9].json; do
      [ -e "$f" ] || continue
      cp "$f" "assets/content/$lang/$kind-lesson-$(basename "$f" | sed "s/^$kind-//")"
      n_eastern=$((n_eastern + 1))
    done
  done
  summary="$summary $lang=$n"
done

# 易經吉凶分數表（語言無關，tools/build_cross.py 產生）
if [ -e "$src/cross/iching_trend.json" ]; then
  cp "$src/cross/iching_trend.json" assets/content/cross-trend.json
  n_cross=$((n_cross + 1))
fi

# 牌面圖：先複製一般檔，再讓重產版（-v2、-v3…）覆蓋。
n_img=0
for pass in normal redo; do
  for f in "$src"/images/webp/[0-9][0-9]-*.webp; do
    [ -e "$f" ] || continue
    case "$(basename "$f")" in
      *-v[0-9]*) [ "$pass" = redo ] || continue ;;
      *) [ "$pass" = normal ] || continue ;;
    esac
    cp "$f" "assets/cards/$(basename "$f" | cut -c1-2).webp"
    [ "$pass" = normal ] && n_img=$((n_img + 1))
  done
done

# 古圖（明《斷易天機》卦影，公有領域）：guying/images/NN.webp → assets/guying/NN.webp；
# <語言>/guying.json → assets/content/<語言>/guying.json；guying/original.json → assets/content/guying-original.json
mkdir -p assets/guying
n_guying=0
for f in "$src"/guying/images/[0-9][0-9].webp; do
  [ -e "$f" ] || continue
  cp "$f" assets/guying/
  n_guying=$((n_guying + 1))
done
if [ -e "$src/guying/original.json" ]; then cp "$src/guying/original.json" assets/content/guying-original.json; fi
for lang in $LANGS; do
  if [ -e "$src/$lang/guying.json" ]; then cp "$src/$lang/guying.json" "assets/content/$lang/guying.json"; fi
done

echo "已匯入解讀（${summary# }）、課程 ${n_lesson} 檔、梅花易數 ${n_meihua} 檔、雙卦交叉 ${n_cross} 檔、東方命理 ${n_eastern} 檔、牌面圖 ${n_img} 張、古圖 ${n_guying} 張"
