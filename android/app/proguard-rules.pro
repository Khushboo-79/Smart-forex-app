# Flutter & plugin reflection keep rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Biometrics (local_auth + androidx.biometric)
-keep class androidx.biometric.** { *; }
-keepclassmembers class androidx.biometric.** { *; }

# Secure storage / Tink crypto
-keepclassmembers class * extends com.google.crypto.tink.shaded.protobuf.GeneratedMessageLite { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# Flutter engine optional Play Core deferred components
-dontwarn com.google.android.play.core.**
