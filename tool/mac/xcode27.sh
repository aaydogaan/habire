#!/bin/bash
# Xcode 27 ve sonrası için bir kez çalıştırılır: bash tool/mac/xcode27.sh
# Kaynak: docs.flutter.dev/release/breaking-changes/uiscenedelegate
set -e
cd "$(dirname "$0")/../.."
cp tool/mac/AppDelegate.xcode27.swift ios/Runner/AppDelegate.swift
plutil -replace UIApplicationSceneManifest -json '{"UIApplicationSupportsMultipleScenes":false,"UISceneConfigurations":{"UIWindowSceneSessionRoleApplication":[{"UISceneClassName":"UIWindowScene","UISceneDelegateClassName":"FlutterSceneDelegate","UISceneConfigurationName":"flutter","UISceneStoryboardFile":"Main"}]}}' ios/Runner/Info.plist
plutil -lint ios/Runner/Info.plist
echo "Tamam. Şimdi: flutter run --release"
