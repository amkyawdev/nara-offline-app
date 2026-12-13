# ONNX Runtime's Java layer talks to libonnxruntime4j_jni.so over JNI, and the
# native side resolves classes, fields and methods by their exact names
# (Java_ai_onnxruntime_...). Renaming or removing any of them makes
# OrtEnvironment.getEnvironment() fail at startup, so keep the whole package.
-keep class ai.onnxruntime.** { *; }
-keepclassmembers class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# LAME's Java layer reaches libandroidlame.so through exact JNI names.
-keep class com.naman14.androidlame.** { *; }
-keepclassmembers class com.naman14.androidlame.** { *; }
-dontwarn com.naman14.androidlame.**

# Any other native entry point in the app or its dependencies.
-keepclasseswithmembernames,includedescriptorclasses class * {
    native <methods>;
}

# Reached only through the Flutter MethodChannel registry, not by direct calls.
-keep class com.myanmar.tts.core.NaraEngine { *; }
-keep class com.myanmar.tts.MainActivity { *; }

# JTransforms/JLargeArrays reference sun.misc.Cleaner and Unsafe, which are not
# part of the Android runtime. The 400-point FFT uses the small-array path.
-dontwarn sun.misc.Cleaner
-dontwarn sun.misc.Unsafe
-dontwarn pl.edu.icm.jlargearrays.**
-keep class pl.edu.icm.jlargearrays.** { *; }
-keep class org.jtransforms.** { *; }

# The stream-copy muxer (libnara_streamcopy.so) looks these up by exact JNI
# names: the native methods on the renderer and ProgressSink.onProgress.
-keep class com.myanmar.tts.core.StreamCopyRenderer { *; }
-keep class com.myanmar.tts.core.StreamCopyRenderer$ProgressSink { *; }
