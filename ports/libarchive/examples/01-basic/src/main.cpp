#include <archive.h>
#include <archive_entry.h>

#include <cassert>
#include <cstring>
#include <iostream>
#include <string>
#include <vector>

int main() {
    const char* ver = archive_version_string();
    assert(ver != nullptr && std::strlen(ver) > 0);

    // Real API roundtrip: write an in-memory pax tar archive and read it back.
    const std::string payload = "gcpkg atomic libarchive roundtrip OK";
    std::vector<unsigned char> buf(65536, 0);
    size_t used = 0;

    struct archive* aw = archive_write_new();
    assert(aw != nullptr);
    assert(archive_write_set_format_pax_restricted(aw) == ARCHIVE_OK);
    assert(archive_write_open_memory(aw, buf.data(), buf.size(), &used) == ARCHIVE_OK);

    struct archive_entry* entry = archive_entry_new();
    archive_entry_set_pathname(entry, "hello/world.txt");
    archive_entry_set_size(entry, static_cast<la_int64_t>(payload.size()));
    archive_entry_set_filetype(entry, AE_IFREG);
    archive_entry_set_perm(entry, 0644);
    assert(archive_write_header(aw, entry) == ARCHIVE_OK);
    assert(archive_write_data(aw, payload.data(), payload.size()) == static_cast<la_ssize_t>(payload.size()));
    archive_entry_free(entry);
    assert(archive_write_close(aw) == ARCHIVE_OK);
    assert(archive_write_free(aw) == ARCHIVE_OK);
    assert(used > 0);

    struct archive* ar = archive_read_new();
    assert(ar != nullptr);
    assert(archive_read_support_format_tar(ar) == ARCHIVE_OK);
    assert(archive_read_open_memory(ar, buf.data(), used) == ARCHIVE_OK);

    struct archive_entry* out_entry = nullptr;
    assert(archive_read_next_header(ar, &out_entry) == ARCHIVE_OK);
    assert(std::string(archive_entry_pathname(out_entry)) == "hello/world.txt");
    std::string read_back(payload.size(), '\0');
    assert(archive_read_data(ar, &read_back[0], read_back.size()) == static_cast<la_ssize_t>(payload.size()));
    assert(read_back == payload);
    assert(archive_read_close(ar) == ARCHIVE_OK);
    assert(archive_read_free(ar) == ARCHIVE_OK);

    std::cout << ver << " roundtrip PASS\n";
    return 0;
}
