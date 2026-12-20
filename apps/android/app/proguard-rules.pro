# Keep JNI entry points and callback for llama.cpp bridge
-keep class com.sopwit.bitech.LlamaBridge {
    native <methods>;
    private void onNativePartial(java.lang.String);
}
