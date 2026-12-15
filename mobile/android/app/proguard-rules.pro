# Flutter ProGuard Rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# Keep Google Tink / EncryptedSharedPreferences classes used by flutter_secure_storage
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**
