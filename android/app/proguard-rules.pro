# Flutter & Android release shrinking keep rules for CivicLens.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep AndroidX / Biometric / Play Services classes used via reflection
-keep class androidx.biometric.** { *; }
-keep class androidx.lifecycle.** { *; }
-keep class com.baseflow.geolocator.** { *; }
-keep class com.baseflow.geocoding.** { *; }
-keep class com.tekartik.sqflite.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class com.csdcorp.speech_to_text.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
# Unused Play Store deferred components referenced by Flutter engine
-dontwarn com.google.android.play.core.**
