# Standard R8/ProGuard rules (clean & AV-friendly)
-keepattributes Signature
-keep class com.aichat.mobile.data.local.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**
