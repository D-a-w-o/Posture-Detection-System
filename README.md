# Posture & Eye Distance Monitor - Flutter App

## Setup Steps (Roman Urdu)

### 1. Flutter SDK install karo (agar pehle se nahi hai)
- https://docs.flutter.dev/get-started/install se install karo
- Terminal mein check karo: `flutter doctor`

### 2. Naya Flutter project banao
```
flutter create posture_monitor
cd posture_monitor
```

### 3. Files replace karo
- `pubspec.yaml` ko is folder ke `pubspec.yaml` se replace karo
- `lib/main.dart` ko is folder ke `lib/main.dart` se replace karo

### 4. Packages install karo
```
flutter pub get
```

### 5. Android permissions add karo
`android/app/src/main/AndroidManifest.xml` mein, `<application>` tag se **upar** ye lines add karo:

```xml
<uses-permission android:name="android.permission.CAMERA" />
```

### 6. minSdkVersion check karo
`android/app/build.gradle` mein:
```
minSdkVersion 21
```
(agar isse kam hai toh badha do)

### 7. Real phone connect karke run karo
(Emulator camera stream ke liye reliable nahi hota, real phone use karo)
```
flutter run
```

## App kaise use karein
1. App khulte hi camera preview dikhega, upar left mein live numbers (Face width, Tilt, Forward-head)
2. **Seedhe baitho**, phir neeche right **"Calibrate"** button dabao
3. Ab jaise hi tum jhukoge ya screen ke paas jaoge, RED warnings dikhengi

## Agar koi error aaye
Screenshot bhej dena, main fix kar dunga. Common issues:
- `MissingPluginException` -> `flutter clean` phir `flutter pub get` phir `flutter run`
- Camera permission denied -> phone settings mein app ko camera access do
- Build error on iOS -> abhi ye sirf Android ke liye test kiya gaya hai
