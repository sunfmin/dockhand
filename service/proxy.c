// Replace both wrappers in place. The terminal and its signal target stay
// with the command and no intermediary translates its exit status.
#ifndef _WIN32
#include <unistd.h>
void dockhand_proxy(const char *script, const char *args) {
    execl("/usr/bin/python3", "python3", "-I", "-S", "-c", script, args, (char *)0);
}
#else
// Returns as a failed exec does.
void dockhand_proxy(const char *script, const char *args) {
    (void)script;
    (void)args;
}
#endif
