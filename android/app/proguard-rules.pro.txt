# ML Kit & Google Play Services Protection
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**

# Camera & Flutter Plugins
-keep class io.flutter.plugins.** { *; }
