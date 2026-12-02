# App icon and launch image

`icon.svg` is the Daybreak icon (issue #155) on its original 108-unit canvas, rebuilt from the
Android adaptive icon (`app/src/main/res/drawable/ic_launcher_*.xml`, which holds the same art scaled
by 2/3 for the launcher mask). `launch.svg` is the same art in a circle, as Android's splash shows it.

```
sips -s format png icon.svg --out icon.png            # 1024×1024, with alpha
swift flatten.swift icon.png icon-1024.png            # App Store icons must have no alpha channel
sips -s format png launch.svg --out launch@3x.png     # 288 px; scale down for @2x (192) and @1x (96)
```

The results are `ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png` and `LaunchIcon.imageset`.
The launch screen is the cream page colour (`LaunchBackground`, `#FFF9F1`) with the icon centred.
