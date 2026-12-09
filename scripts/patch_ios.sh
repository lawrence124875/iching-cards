#!/usr/bin/env bash
# iOS 平台設定（REFERENCE §9.1、§24）：ios/ 由 CI 以 flutter create 產生，這裡套用 App 設定。
# 只在 macOS CI 執行（用 PlistBuddy）。目前只做「不簽章建置」驗證能編譯；簽章與上架等 Apple 開發者帳號。
set -euo pipefail
PLIST=ios/Runner/Info.plist
PB=/usr/libexec/PlistBuddy
set_str() { $PB -c "Set :$1 $2" "$PLIST" 2>/dev/null || $PB -c "Add :$1 string $2" "$PLIST"; }

# Bundle ID 與 Android applicationId 相同（§9.1）
sed -i '' 's/PRODUCT_BUNDLE_IDENTIFIER = com\.lclab\.ichingCards;/PRODUCT_BUNDLE_IDENTIFIER = com.lclab.qiangua;/' ios/Runner.xcodeproj/project.pbxproj
grep -q 'PRODUCT_BUNDLE_IDENTIFIER = com.lclab.qiangua;' ios/Runner.xcodeproj/project.pbxproj

# 顯示名稱（主畫面圖示下方）
set_str CFBundleDisplayName "謙卦"

# 介面語言：iOS 只會把清單內的語言交給 Flutter，少了會一律退回英文
$PB -c "Delete :CFBundleLocalizations" "$PLIST" 2>/dev/null || true
$PB -c "Add :CFBundleLocalizations array" "$PLIST"
i=0
for lang in zh-Hant zh-Hans en ja ko vi es pt-BR id th ar de fr it tr pl; do
  $PB -c "Add :CFBundleLocalizations:$i string $lang" "$PLIST"; i=$((i + 1))
done

# AdMob App ID（沒設定用 Google 官方 iOS 測試 ID；少了這個 SDK 啟動就會當掉）
set_str GADApplicationIdentifier "${ADMOB_IOS_APP_ID:-ca-app-pub-3940256099942544~1458002511}"

# 呼吸音景背景播放（audio_service）
$PB -c "Delete :UIBackgroundModes" "$PLIST" 2>/dev/null || true
$PB -c "Add :UIBackgroundModes array" "$PLIST"
$PB -c "Add :UIBackgroundModes:0 string audio" "$PLIST"

# 匯出備份檔時讓「檔案」App 看得到（file_picker／share_plus）
$PB -c "Add :UISupportsDocumentBrowser bool true" "$PLIST" 2>/dev/null || true

# 最低版本：Firebase、AdMob、RevenueCat 皆需 iOS 13 以上；取 15 以免各套件升級時再改
# （Podfile 平常在第一次建置時才產生；這裡先從 Flutter 範本複製，才能先設定平台版本）
if [ ! -f ios/Podfile ]; then
  cp "$(dirname "$(command -v flutter)")/../packages/flutter_tools/templates/cocoapods/Podfile-ios" ios/Podfile
fi
sed -i '' "s/^# *platform :ios, .*/platform :ios, '15.0'/" ios/Podfile
grep -q "^platform :ios, '15.0'" ios/Podfile
sed -i '' 's/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]*;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/' ios/Runner.xcodeproj/project.pbxproj

# 卦記回顧提醒：App 在前景時也顯示通知（flutter_local_notifications 的 iOS 說明）
APPDELEGATE=ios/Runner/AppDelegate.swift
if [ -f "$APPDELEGATE" ] && ! grep -q UNUserNotificationCenter "$APPDELEGATE"; then
  perl -0pi -e 's/import UIKit\n/import UIKit\nimport UserNotifications\n/; s/(\n\s*)(return super\.application\(application, didFinishLaunchingWithOptions)/$1UNUserNotificationCenter.current().delegate = self$1$2/' "$APPDELEGATE"
  grep -q 'UNUserNotificationCenter.current().delegate = self' "$APPDELEGATE"
fi

# 今日一卦桌面小工具（iOS 17+，WidgetKit 擴充＋App Group；ios_extra/，做法同奇門羅盤）。
# App Group 名稱由側載工具（Impactor）決定，App 與小工具都從 embedded.mobileprovision 讀（QianGroup.swift）。
cp ios_extra/Runner/* ios/Runner/
cp ios_extra/QianguaWidget/QianGroup.swift ios/Runner/
rm -rf ios/QianguaWidget && cp -R ios_extra/QianguaWidget ios/QianguaWidget
gem list -i xcodeproj >/dev/null || gem install --user-install xcodeproj
ruby scripts/ios_add_widget.rb
perl -0pi -e 's/^([ \t]*)(GeneratedPluginRegistrant\.register\(with: ([\w.]+)\))/$1$2\n$1QianWidgetChannel.register($3.registrar(forPlugin: "QianWidget"))/m' "$APPDELEGATE"
grep -q 'QianWidgetChannel.register' "$APPDELEGATE"

# App 圖示：換掉 flutter create 的預設圖示。單一 1024 尺寸（Xcode 14+ 編譯時自動產生各尺寸），
# 不透明底（App Store 不接受透明圖示），來源 branding/icon-1024.png。
ICONSET=ios/Runner/Assets.xcassets/AppIcon.appiconset
rm -rf "$ICONSET"
cp -R branding/ios/AppIcon.appiconset "$ICONSET"

echo "iOS 設定完成：com.lclab.qiangua、11 種介面語言、AdMob ${ADMOB_IOS_APP_ID:+正式}${ADMOB_IOS_APP_ID:-測試} App ID、背景播放、App 圖示、桌面小工具"
