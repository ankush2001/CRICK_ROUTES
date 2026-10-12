#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "lzfse.h"
static unsigned char *read_file(const char *path,size_t *size) {
 FILE *file=fopen(path,"rb");if(!file)return NULL;
 if(fseek(file,0,SEEK_END)!=0){fclose(file);return NULL;}long n=ftell(file);rewind(file);
 if(n<=0||n>25*1024*1024){fclose(file);return NULL;}
 unsigned char *data=malloc((size_t)n);if(!data){fclose(file);return NULL;}
 *size=fread(data,1,(size_t)n,file);fclose(file);if(*size!=(size_t)n){free(data);return NULL;}return data;
}
int main(int argc,char **argv){
 if(argc!=3)return 2;size_t packed_size=0,expected_size=0;
 unsigned char *packed=read_file(argv[1],&packed_size),*expected=read_file(argv[2],&expected_size);
 if(!packed||!expected)return 3;
 unsigned char *output=malloc(expected_size+1);if(!output)return 4;
 size_t count=lzfse_decode_buffer(output,expected_size+1,packed,packed_size,NULL);
 if(count!=expected_size||memcmp(output,expected,expected_size)!=0)return 5;
 unsigned char bounded[65];count=lzfse_decode_buffer(bounded,sizeof(bounded),packed,packed_size,NULL);
 if(count!=sizeof(bounded))return 6; /* The JNI importer rejects count > its configured limit. */
 unsigned char corrupt[8]={0};if(lzfse_decode_buffer(output,expected_size+1,corrupt,sizeof(corrupt),NULL)!=0)return 7;
 free(output);free(expected);free(packed);puts("LZFSE cross-platform conformance: payload, output bound, corrupt stream passed.");return 0;
}
