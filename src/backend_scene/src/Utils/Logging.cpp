#include "Logging.h"
#include <cstdio>
#include <cstdarg>
#include <cstdlib>
#include <filesystem>
#include <fcntl.h>
#include <unistd.h>

#include "Sha.hpp"

constexpr const char* level_names[] = { "INFO", "ERROR" };
constexpr const char* level_fmt[]   = { "%-5s", "%-5s %s:%d " };

void WallpaperLog(int level, const char* file, int line, const char* fmt, ...) {
    std::va_list args;
    std::fprintf(stderr, level_fmt[level], level_names[level], file, line);
    {
        va_start(args, fmt);
        std::vfprintf(stderr, fmt, args);
        va_end(args);
    }
    std::fprintf(stderr, "\n");
    std::fflush(stderr);
}

// Debug dumps (such as a failed shader's source) go to the user's private runtime
// directory. A predictable name in the shared /tmp could be planted or symlinked by
// another local user, and a failed open must not crash the host (plasmashell).
// Returns the path written, or an empty string when nothing was saved.
std::string logToTmpfileWithSha1(std::span<const char> in, const char* fmt, ...) {
    const char* runtime = std::getenv("XDG_RUNTIME_DIR");
    if (runtime == nullptr || runtime[0] != '/') return {};
    std::error_code             ec;
    const std::filesystem::path dir = std::filesystem::path(runtime) / "wescene-renderer";
    std::filesystem::create_directories(dir, ec);
    if (ec) return {};
    const std::string path = (dir / utils::genSha1(in)).native();
    const int         fd =
        ::open(path.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return {};
    std::FILE* file = ::fdopen(fd, "w");
    if (file == nullptr) {
        ::close(fd);
        return {};
    }
    std::va_list args;
    va_start(args, fmt);
    std::vfprintf(file, fmt, args);
    va_end(args);
    std::fprintf(file, "\n");
    std::fclose(file);
    return path;
}
