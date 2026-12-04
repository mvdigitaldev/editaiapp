# O release liga o R8. Ele renomeia o campo `platform_` do proto de log do
# MediaPipe. Na arranque o Face Landmarker procura esse nome por reflexão,
# falha, e o reconhecimento devolve zero rostos. O debug não passa pelo R8.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
-dontwarn com.google.protobuf.**
-dontwarn com.google.mediapipe.**

-keep class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keep class * extends com.google.protobuf.GeneratedMessageLite$ExtendableMessage { *; }
-keep class * extends com.google.protobuf.GeneratedMessage { *; }

# O Graph do MediaPipe arranca pelo Flogger, que lê o stack trace para achar
# quem fez o log. O optimize do R8 apaga esse frame e o init rebenta com
# "no caller found on the stack", antes de qualquer detecção.
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.common.flogger.**
-keepattributes SourceFile,LineNumberTable,InnerClasses,EnclosingMethod,Signature
-dontoptimize
