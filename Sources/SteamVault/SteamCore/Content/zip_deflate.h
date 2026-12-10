#ifndef STEAMVAULT_ZIP_DEFLATE_H
#define STEAMVAULT_ZIP_DEFLATE_H
#include <stdint.h>
int sv_zip_deflate_append(const char *input_path, const char *archive_path,
                          uint32_t *crc_out, uint32_t *uncompressed_out,
                          uint32_t *compressed_out);
#endif
