One Gallery Pro - GitHub build package (fixed, ready to push)

Files:
  pubspec.yaml
  .github/workflows/build.yml
  assets/icon.png          (adaptive icon)
  assets/icon_legacy.png   (old-style icon)
  lib/main.dart
  lib/editor.dart
  .gitignore

Upload from Termux:
  unzip -o ~/storage/downloads/OneGallery.zip -d ~
  cd ~/one_gallery
  git init
  git add .
  git commit -m "first"
  git branch -M main
  git remote add origin https://github.com/<USERNAME>/<REPO>.git
  git push -u origin main        (password = GitHub token)

Then open GitHub -> Actions -> "Build One Gallery APK" -> when green, Artifacts -> One-Gallery-APK.
