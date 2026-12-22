#ifndef _WIN32
// Replace both wrappers in place. The terminal and its signal target stay
// with the command and no intermediary translates its exit status.
#include <unistd.h>
void dockhand_proxy(const char *script, const char *args) {
    execl("/usr/bin/python3", "python3", "-I", "-S", "-c", script, args, (char *)0);
}
#else
// Holder commands require a local Mac. Returning lets main report that requirement.
void dockhand_proxy(const char *script, const char *args) {
    (void)script;
    (void)args;
}
#endif
