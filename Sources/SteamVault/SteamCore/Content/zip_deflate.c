#include "zip_deflate.h"
#include <stdio.h>
#include <zlib.h>
#include <limits.h>

int sv_zip_deflate_append(const char *input_path, const char *archive_path,
                          uint32_t *crc_out, uint32_t *uncompressed_out,
                          uint32_t *compressed_out) {
    FILE *in = fopen(input_path, "rb");
    if (!in) return -1;
    FILE *out = fopen(archive_path, "ab");
    if (!out) { fclose(in); return -2; }

    z_stream stream = {0};
    int zr = deflateInit2(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED,
                          -MAX_WBITS, 8, Z_DEFAULT_STRATEGY);
    if (zr != Z_OK) { fclose(in); fclose(out); return -3; }

    unsigned char input[262144];
    unsigned char output[262144];
    uint32_t crc = crc32(0L, Z_NULL, 0);
    uint64_t total_in = 0, total_out = 0;
    int result = 0;

    for (;;) {
        size_t n = fread(input, 1, sizeof(input), in);
        if (ferror(in)) { result = -4; break; }
        if (n > 0) {
            if (total_in + n > UINT32_MAX) { result = -5; break; }
            crc = crc32(crc, input, (uInt)n);
            total_in += n;
        }
        stream.next_in = input;
        stream.avail_in = (uInt)n;
        int flush = feof(in) ? Z_FINISH : Z_NO_FLUSH;
        do {
            stream.next_out = output;
            stream.avail_out = (uInt)sizeof(output);
            zr = deflate(&stream, flush);
            if (zr != Z_OK && zr != Z_STREAM_END) { result = -6; break; }
            size_t have = sizeof(output) - stream.avail_out;
            if (total_out + have > UINT32_MAX) { result = -5; break; }
            if (have && fwrite(output, 1, have, out) != have) { result = -7; break; }
            total_out += have;
        } while (stream.avail_out == 0 || (flush == Z_FINISH && zr != Z_STREAM_END));
        if (result || zr == Z_STREAM_END) break;
    }

    deflateEnd(&stream);
    if (fclose(in) != 0 && !result) result = -8;
    if (fclose(out) != 0 && !result) result = -9;
    if (result) return result;
    *crc_out = crc;
    *uncompressed_out = (uint32_t)total_in;
    *compressed_out = (uint32_t)total_out;
    return 0;
}
