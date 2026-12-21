# ML Kit text recognition (the bill reader) builds some of its classes by reflection. The release
# shrinker (R8) breaks them, and reading then fails with a NullPointerException inside ML Kit,
# which the app shows as "No text found". Keep ML Kit and its internal classes as they are.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-dontwarn com.google.mlkit.**
