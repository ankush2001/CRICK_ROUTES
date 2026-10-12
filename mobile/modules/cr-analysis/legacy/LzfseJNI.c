#include <jni.h>
#include <stdlib.h>
#include "lzfse.h"
static void fail(JNIEnv *env, const char *message) {
  jclass type = (*env)->FindClass(env, "java/lang/IllegalArgumentException");
  if (type) (*env)->ThrowNew(env, type, message);
}
JNIEXPORT jbyteArray JNICALL Java_app_crickroutes_analysis_LzfseNative_decode(JNIEnv *env, jobject self, jbyteArray source, jint limit) {
  (void)self;
  if (!source || limit <= 0 || limit > 25 * 1024 * 1024) { fail(env,"Invalid backup size limit."); return NULL; }
  jsize length = (*env)->GetArrayLength(env, source);
  if (length <= 0 || length > 25 * 1024 * 1024) { fail(env,"Invalid compressed backup size."); return NULL; }
  jbyte *input = (*env)->GetByteArrayElements(env, source, NULL);
  if (!input) return NULL;
  size_t capacity = (size_t)limit + 1;
  uint8_t *output = malloc(capacity);
  if (!output) { (*env)->ReleaseByteArrayElements(env,source,input,JNI_ABORT); fail(env,"Not enough memory to open this backup."); return NULL; }
  size_t count = lzfse_decode_buffer(output,capacity,(const uint8_t *)input,(size_t)length,NULL);
  (*env)->ReleaseByteArrayElements(env,source,input,JNI_ABORT);
  if (!count || count > (size_t)limit) { free(output); fail(env,"The backup is corrupt or exceeds the 25 MB expansion limit."); return NULL; }
  jbyteArray result = (*env)->NewByteArray(env,(jsize)count);
  if(result) (*env)->SetByteArrayRegion(env,result,0,(jsize)count,(const jbyte *)output);
  free(output);
  return result;
}
