#define _GNU_SOURCE
#include "core.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/videodev2.h>
#include <pty.h>
#include <pwd.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

void owp_free(void *ptr)
{
    free(ptr);
}

static char *xstrdup(const char *value)
{
    if (!value)
        return NULL;
    size_t len = strlen(value);
    char *copy = (char *)malloc(len + 1);
    if (!copy)
        return NULL;
    memcpy(copy, value, len + 1);
    return copy;
}

char *owp_home_dir(void)
{
    const char *home = getenv("HOME");
    if (home && home[0])
        return xstrdup(home);

    struct passwd pwd;
    struct passwd *result = NULL;
    char buffer[4096];
    if (getpwuid_r(getuid(), &pwd, buffer, sizeof(buffer), &result) == 0
            && result && result->pw_dir)
        return xstrdup(result->pw_dir);
    return xstrdup("/");
}

static bool buffer_append(char **buffer, size_t *length, size_t *capacity,
                          const char *text, size_t text_len)
{
    if (*length + text_len + 1 > *capacity) {
        size_t wanted = (*length + text_len + 1) * 2;
        if (wanted < 64)
            wanted = 64;
        char *grown = (char *)realloc(*buffer, wanted);
        if (!grown)
            return false;
        *buffer = grown;
        *capacity = wanted;
    }
    memcpy(*buffer + *length, text, text_len);
    *length += text_len;
    (*buffer)[*length] = '\0';
    return true;
}

char *owp_expand_path(const char *path)
{
    if (!path)
        path = "";
    const char *p = path;
    char *out = NULL;
    size_t len = 0;
    size_t cap = 0;
    if (!buffer_append(&out, &len, &cap, "", 0))
        return NULL;

    if (p[0] == '~' && (p[1] == '/' || p[1] == '\0')) {
        char *home = owp_home_dir();
        if (!home)
            home = xstrdup("/");
        if (!buffer_append(&out, &len, &cap, home, strlen(home))) {
            free(home);
            free(out);
            return NULL;
        }
        free(home);
        ++p;
    }

    while (*p) {
        if (*p == '$') {
            const char *name_start = NULL;
            const char *name_end = NULL;
            if (p[1] == '{') {
                name_start = p + 2;
                name_end = strchr(name_start, '}');
                if (!name_end) {
                    if (!buffer_append(&out, &len, &cap, "$", 1)) {
                        free(out);
                        return NULL;
                    }
                    ++p;
                    continue;
                }
                p = name_end + 1;
            } else if ((p[1] >= 'A' && p[1] <= 'Z')
                       || (p[1] >= 'a' && p[1] <= 'z')
                       || p[1] == '_') {
                name_start = p + 1;
                name_end = name_start;
                while ((*name_end >= 'A' && *name_end <= 'Z')
                       || (*name_end >= 'a' && *name_end <= 'z')
                       || (*name_end >= '0' && *name_end <= '9')
                       || *name_end == '_')
                    ++name_end;
                p = name_end;
            } else {
                if (!buffer_append(&out, &len, &cap, "$", 1)) {
                    free(out);
                    return NULL;
                }
                ++p;
                continue;
            }
            size_t name_len = (size_t)(name_end - name_start);
            char *name = (char *)malloc(name_len + 1);
            if (!name) {
                free(out);
                return NULL;
            }
            memcpy(name, name_start, name_len);
            name[name_len] = '\0';
            const char *value = getenv(name);
            free(name);
            if (value && value[0]) {
                if (!buffer_append(&out, &len, &cap, value, strlen(value))) {
                    free(out);
                    return NULL;
                }
            }
            continue;
        }
        if (!buffer_append(&out, &len, &cap, p, 1)) {
            free(out);
            return NULL;
        }
        ++p;
    }
    return out;
}

char *owp_read_text_file(const char *path, size_t max_bytes)
{
    if (!path)
        return NULL;
    FILE *file = fopen(path, "rb");
    if (!file)
        return NULL;
    if (max_bytes == 0)
        max_bytes = (size_t)-1;
    char *data = (char *)malloc(max_bytes + 1);
    if (!data) {
        fclose(file);
        return NULL;
    }
    size_t total = 0;
    while (total < max_bytes) {
        size_t wanted = max_bytes - total;
        if (wanted > 65536)
            wanted = 65536;
        size_t got = fread(data + total, 1, wanted, file);
        total += got;
        if (got < wanted)
            break;
    }
    fclose(file);
    data[total] = '\0';
    return data;
}

static char *parent_directory(const char *path)
{
    const char *slash = strrchr(path, '/');
    if (!slash)
        return xstrdup(".");
    if (slash == path)
        return xstrdup("/");
    size_t len = (size_t)(slash - path);
    char *parent = (char *)malloc(len + 1);
    if (!parent)
        return NULL;
    memcpy(parent, path, len);
    parent[len] = '\0';
    return parent;
}

static char *temporary_path(const char *path)
{
    const char *slash = strrchr(path, '/');
    const char *dot = strrchr(path, '.');
    if (dot && (!slash || dot > slash + 1)) {
        size_t prefix = (size_t)(dot - path);
        char *tmp = (char *)malloc(prefix + 5);
        if (!tmp)
            return NULL;
        memcpy(tmp, path, prefix);
        memcpy(tmp + prefix, ".tmp", 5);
        return tmp;
    }
    size_t len = strlen(path);
    char *tmp = (char *)malloc(len + 5);
    if (!tmp)
        return NULL;
    memcpy(tmp, path, len);
    memcpy(tmp + len, ".tmp", 5);
    return tmp;
}

bool owp_mkdir_p(const char *path)
{
    if (!path || !path[0])
        return false;
    char *tmp = xstrdup(path);
    if (!tmp)
        return false;
    size_t len = strlen(tmp);
    while (len > 1 && tmp[len - 1] == '/')
        tmp[--len] = '\0';
    for (char *p = tmp + 1; *p; ++p) {
        if (*p != '/')
            continue;
        *p = '\0';
        if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
            free(tmp);
            return false;
        }
        *p = '/';
    }
    bool ok = true;
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST)
        ok = false;
    struct stat st;
    if (ok && stat(tmp, &st) != 0)
        ok = false;
    if (ok && !S_ISDIR(st.st_mode))
        ok = false;
    free(tmp);
    return ok;
}

bool owp_write_file_atomic(const char *path, const char *data, size_t length)
{
    if (!path || !path[0] || (!data && length > 0))
        return false;
    char *parent = parent_directory(path);
    char *tmp = temporary_path(path);
    if (!parent || !tmp) {
        free(parent);
        free(tmp);
        return false;
    }
    bool ok = owp_mkdir_p(parent);
    if (ok) {
        FILE *file = fopen(tmp, "wb");
        if (!file) {
            ok = false;
        } else {
            size_t written = length ? fwrite(data, 1, length, file) : 0;
            if (written != length)
                ok = false;
            if (fflush(file) != 0)
                ok = false;
            fsync(fileno(file));
            if (fclose(file) != 0)
                ok = false;
        }
    }
    if (ok && rename(tmp, path) != 0)
        ok = false;
    if (!ok)
        unlink(tmp);
    free(parent);
    free(tmp);
    return ok;
}

bool owp_path_exists(const char *path)
{
    struct stat st;
    return path && stat(path, &st) == 0;
}

bool owp_delete_path(const char *path)
{
    if (!path || !path[0])
        return false;
    struct stat st;
    if (lstat(path, &st) != 0)
        return false;
    if (S_ISDIR(st.st_mode))
        return rmdir(path) == 0;
    return unlink(path) == 0;
}

bool owp_create_folder(const char *parent, const char *name)
{
    if (!name || !name[0] || strcmp(name, ".") == 0
            || strcmp(name, "..") == 0 || strchr(name, '/'))
        return false;
    char *base = owp_expand_path(parent && parent[0] ? parent : "~");
    if (!base)
        return false;
    size_t len = strlen(base) + strlen(name) + 2;
    char *full = (char *)malloc(len);
    if (!full) {
        free(base);
        return false;
    }
    snprintf(full, len, "%s/%s", base, name);
    bool ok = mkdir(full, 0755) == 0;
    free(full);
    free(base);
    return ok;
}

static int entry_compare(const void *left, const void *right)
{
    const owp_dir_entry *a = (const owp_dir_entry *)left;
    const owp_dir_entry *b = (const owp_dir_entry *)right;
    if (a->is_dir != b->is_dir)
        return a->is_dir ? -1 : 1;
    return strcasecmp(a->name, b->name);
}

owp_dir_list *owp_list_directory(const char *path)
{
    if (!path || !path[0])
        return NULL;
    DIR *dir = opendir(path);
    if (!dir)
        return NULL;
    owp_dir_list *list = (owp_dir_list *)calloc(1, sizeof(*list));
    if (!list) {
        closedir(dir);
        return NULL;
    }
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0
                || strcmp(entry->d_name, "..") == 0)
            continue;
        size_t len = strlen(path) + strlen(entry->d_name) + 2;
        char *full = (char *)malloc(len);
        if (!full)
            continue;
        snprintf(full, len, "%s/%s", path, entry->d_name);
        struct stat st;
        if (stat(full, &st) != 0) {
            free(full);
            continue;
        }
        owp_dir_entry *grown = (owp_dir_entry *)realloc(
            list->entries, (list->count + 1) * sizeof(owp_dir_entry));
        if (!grown) {
            free(full);
            continue;
        }
        list->entries = grown;
        owp_dir_entry *item = &list->entries[list->count];
        item->name = xstrdup(entry->d_name);
        item->path = full;
        item->is_dir = S_ISDIR(st.st_mode);
        item->size = (long long)st.st_size;
        item->mtime = (long long)st.st_mtime;
        ++list->count;
    }
    closedir(dir);
    if (list->count > 1)
        qsort(list->entries, list->count, sizeof(owp_dir_entry),
              entry_compare);
    return list;
}

void owp_dir_list_free(owp_dir_list *list)
{
    if (!list)
        return;
    for (size_t i = 0; i < list->count; ++i) {
        free(list->entries[i].name);
        free(list->entries[i].path);
    }
    free(list->entries);
    free(list);
}

char *owp_format_size(long long size)
{
    if (size < 0)
        size = 0;
    static const char *units[] = {"B", "KB", "MB", "GB", "TB"};
    double value = (double)size;
    int unit = 0;
    while (value >= 1024.0 && unit < 4) {
        value /= 1024.0;
        ++unit;
    }
    char buffer[64];
    if (unit == 0)
        snprintf(buffer, sizeof(buffer), "%lld B", size);
    else
        snprintf(buffer, sizeof(buffer), "%.1f %s", value, units[unit]);
    return xstrdup(buffer);
}

/* ---------------------------------------------------------------- terminal */
struct owp_pty {
    int master;
    pid_t pid;
};

owp_pty *owp_pty_create(const char *cwd)
{
    int master = -1;
    int slave = -1;
    if (openpty(&master, &slave, NULL, NULL, NULL) != 0)
        return NULL;

    pid_t pid = fork();
    if (pid < 0) {
        close(master);
        close(slave);
        return NULL;
    }
    if (pid == 0) {
        close(master);
        setsid();
        ioctl(slave, TIOCSCTTY, 0);
        dup2(slave, STDIN_FILENO);
        dup2(slave, STDOUT_FILENO);
        dup2(slave, STDERR_FILENO);
        /* Disable terminal echo silently instead of injecting `stty -echo`
         * into the shell, which used to be printed into TerminalApp. */
        struct termios term;
        if (tcgetattr(STDIN_FILENO, &term) == 0) {
            term.c_lflag &= ~(tcflag_t)ECHO;
            (void)tcsetattr(STDIN_FILENO, TCSANOW, &term);
        }
        if (slave > STDERR_FILENO)
            close(slave);
        if (cwd && cwd[0])
            (void)chdir(cwd);
        /* Give interactive commands a complete, predictable environment even
         * when the shell was launched from a minimal kiosk session. */
        const char *home = getenv("HOME");
        if (!home || !home[0]) {
            char *resolved = owp_home_dir();
            if (resolved) {
                setenv("HOME", resolved, 1);
                free(resolved);
            }
        }
        const char *path = getenv("PATH");
        if (!path || !path[0])
            path = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";
        /* Make `owpfetch` resolvable without touching /usr/local/bin: /opt/owp
         * is the installed data dir, ./build is what `./run.sh` produces.
         * Existing components are never duplicated, and the caller's PATH is
         * preserved behind them. */
        char full_path[4096];
        int full_len = snprintf(full_path, sizeof(full_path), "%s%s%s",
                                strstr(path, "/opt/owp") == NULL
                                    ? "/opt/owp:" : "",
                                strstr(path, "./build") == NULL
                                    ? "./build:" : "",
                                path);
        if (full_len > 0 && (size_t)full_len < sizeof(full_path))
            setenv("PATH", full_path, 1);
        else
            setenv("PATH", path, 1);
        setenv("TERM", "xterm-256color", 1);
        setenv("COLORTERM", "truecolor", 1);
        setenv("PS1", "", 1);
        setenv("PROMPT", "", 1);
        execl("/bin/sh", "sh", "-i", (char *)NULL);
        _exit(127);
    }

    close(slave);
    int flags = fcntl(master, F_GETFL, 0);
    if (flags >= 0)
        (void)fcntl(master, F_SETFL, flags | O_NONBLOCK);
    owp_pty *pty = (owp_pty *)calloc(1, sizeof(*pty));
    if (!pty) {
        kill(pid, SIGTERM);
        close(master);
        return NULL;
    }
    pty->master = master;
    pty->pid = pid;
    /* Make `owpfetch` available inside the built-in terminal: prefer the
     * standalone binary next to owp-shell, fall back to `owp-shell --fetch`. */
    char self_path[512] = {0};
    ssize_t self_len = readlink("/proc/self/exe", self_path, sizeof(self_path) - 1);
    if (self_len < 0)
        self_path[0] = '\0';
    else
        self_path[self_len] = '\0';

    /* Best-effort: ensure ~/.bashrc has an owpfetch alias (idempotent). */
    char *home = owp_home_dir();
    if (home) {
        char bashrc[1024];
        snprintf(bashrc, sizeof(bashrc), "%s/.bashrc", home);
        char *existing = owp_read_text_file(bashrc, 256 * 1024);
        if (!existing || strstr(existing, "owpfetch") == NULL) {
            FILE *f = fopen(bashrc, "a");
            if (f) {
                if (self_path[0])
                    fprintf(f, "\n# OWP Metro fetch\nalias owpfetch='%s --fetch'\n", self_path);
                else
                    fprintf(f, "\n# OWP Metro fetch\nalias owpfetch='owp-shell --fetch'\n");
                fclose(f);
            }
        }
        free(existing);
        free(home);
    }

    /* Do not inject shell setup commands into the PTY: they would be echoed
     * into TerminalApp before `stty -echo` takes effect.  The owpfetch alias
     * is installed in ~/.bashrc above (and /opt/owp provides the binary), so
     * the terminal starts with a clean buffer. */
    return pty;
}

void owp_pty_destroy(owp_pty *pty)
{
    if (!pty)
        return;
    if (pty->pid > 0) {
        /* Terminate the whole foreground process group, then reap the shell so
         * closing TerminalApp never leaves an orphaned child behind. */
        if (kill(-pty->pid, SIGTERM) != 0)
            (void)kill(pty->pid, SIGTERM);
        bool reaped = false;
        for (int attempt = 0; attempt < 20; ++attempt) {
            pid_t result = waitpid(pty->pid, NULL, WNOHANG);
            if (result == pty->pid) {
                reaped = true;
                break;
            }
            usleep(5000);
        }
        if (!reaped) {
            (void)kill(-pty->pid, SIGKILL);
            (void)kill(pty->pid, SIGKILL);
            (void)waitpid(pty->pid, NULL, 0);
        }
    }
    if (pty->master >= 0)
        close(pty->master);
    free(pty);
}

int owp_pty_fd(const owp_pty *pty)
{
    return pty ? pty->master : -1;
}

pid_t owp_pty_pid(const owp_pty *pty)
{
    return pty ? pty->pid : -1;
}

ssize_t owp_pty_read(owp_pty *pty, void *buffer, size_t size)
{
    if (!pty || pty->master < 0)
        return -1;
    ssize_t got = read(pty->master, buffer, size);
    if (got < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK)
            return -2;
        if (errno == EIO)
            return 0;
    }
    return got;
}

ssize_t owp_pty_write(owp_pty *pty, const char *data, size_t size)
{
    if (!pty || pty->master < 0 || !data)
        return -1;
    return write(pty->master, data, size);
}

int owp_pty_send_sigint(owp_pty *pty)
{
    if (!pty || pty->master < 0)
        return -1;
    /* A real terminal turns ^C into SIGINT for the foreground job. */
    const char interrupt = 3;
    ssize_t written = write(pty->master, &interrupt, 1);
    if (pty->pid > 0)
        (void)kill(-pty->pid, SIGINT);
    return written == 1 ? 0 : -1;
}

int owp_pty_change_dir(owp_pty *pty, const char *path)
{
    if (!pty || pty->master < 0 || !path)
        return -1;
    size_t len = strlen(path);
    char *escaped = (char *)malloc(len * 4 + 1);
    if (!escaped)
        return -1;
    size_t out = 0;
    for (size_t i = 0; i < len; ++i) {
        if (path[i] == '\'') {
            memcpy(escaped + out, "'\\''", 4);
            out += 4;
        } else {
            escaped[out++] = path[i];
        }
    }
    escaped[out] = '\0';
    size_t command_len = out + 16;
    char *command = (char *)malloc(command_len);
    if (!command) {
        free(escaped);
        return -1;
    }
    int n = snprintf(command, command_len, "cd -- '%s'\n", escaped);
    ssize_t written = n > 0 ? write(pty->master, command, (size_t)n) : -1;
    free(command);
    free(escaped);
    return written >= 0 ? 0 : -1;
}

/* --------------------------------------------------------- system details */
static bool read_small_file(const char *path, char *buffer, size_t size)
{
    FILE *file = fopen(path, "rb");
    if (!file)
        return false;
    size_t got = fread(buffer, 1, size - 1, file);
    fclose(file);
    buffer[got] = '\0';
    while (got > 0 && (buffer[got - 1] == '\n'
                       || buffer[got - 1] == '\r'
                       || buffer[got - 1] == ' '))
        buffer[--got] = '\0';
    return true;
}

bool owp_battery_present(void)
{
    DIR *dir = opendir("/sys/class/power_supply");
    if (!dir)
        return false;
    bool present = false;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.')
            continue;
        char path[512];
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/type",
                 entry->d_name);
        char type[64];
        if (read_small_file(path, type, sizeof(type))
                && strcmp(type, "Battery") == 0) {
            present = true;
            break;
        }
    }
    closedir(dir);
    return present;
}

bool owp_battery_charging(void)
{
    DIR *dir = opendir("/sys/class/power_supply");
    if (!dir)
        return true;
    bool charging = false;
    bool found = false;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.')
            continue;
        char path[512];
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/type",
                 entry->d_name);
        char type[64];
        if (!read_small_file(path, type, sizeof(type))
                || strcmp(type, "Battery") != 0)
            continue;
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/status",
                 entry->d_name);
        char status[64];
        if (read_small_file(path, status, sizeof(status))) {
            found = true;
            charging = strcasecmp(status, "Charging") == 0
                    || strcasecmp(status, "Full") == 0;
            break;
        }
    }
    closedir(dir);
    /* A desktop or VM without a physical pack is always "on mains". */
    if (!found)
        return true;
    return charging;
}

int owp_battery_percent(void)
{
    DIR *dir = opendir("/sys/class/power_supply");
    if (!dir)
        return -1;
    int percent = -1;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.')
            continue;
        char path[512];
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/type",
                 entry->d_name);
        char type[64];
        if (!read_small_file(path, type, sizeof(type))
                || strcmp(type, "Battery") != 0)
            continue;
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/capacity",
                 entry->d_name);
        char capacity[64];
        if (read_small_file(path, capacity, sizeof(capacity))) {
            int value = atoi(capacity);
            if (value >= 0 && value <= 100) {
                percent = value;
                break;
            }
        }
    }
    closedir(dir);
    /* No physical battery (desktop host, VM): report a full, charging pack
     * instead of the raw -1 so the UI never renders "-1%". */
    if (percent < 0)
        percent = 100;
    return percent;
}

char *owp_battery_status(void)
{
    DIR *dir = opendir("/sys/class/power_supply");
    if (!dir)
        return xstrdup("Unknown");
    char *status = NULL;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.')
            continue;
        char path[512];
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/type",
                 entry->d_name);
        char type[64];
        if (!read_small_file(path, type, sizeof(type))
                || strcmp(type, "Battery") != 0)
            continue;
        snprintf(path, sizeof(path), "/sys/class/power_supply/%s/status",
                 entry->d_name);
        char value[64];
        if (read_small_file(path, value, sizeof(value))) {
            status = xstrdup(value);
            break;
        }
    }
    closedir(dir);
    if (!status)
        return xstrdup("Charging");
    return status;
}

char *owp_memory_info(void)
{
    return owp_read_text_file("/proc/meminfo", 1024 * 1024);
}

char *owp_cpu_info(void)
{
    return owp_read_text_file("/proc/cpuinfo", 1024 * 1024);
}

/* ----------------------------------------------------- power / hardware */
static bool owp_system_mode(void)
{
    const char *mode = getenv("OWP_SYSTEM_MODE");
    if (mode && strcmp(mode, "1") == 0)
        return true;
    return access("/etc/owp-live-iso", F_OK) == 0;
}

static bool run_program(const char *program, char *const argv[])
{
    pid_t pid = fork();
    if (pid < 0)
        return false;
    if (pid == 0) {
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDOUT_FILENO);
            dup2(devnull, STDERR_FILENO);
            if (devnull > STDERR_FILENO)
                close(devnull);
        }
        execvp(program, argv);
        _exit(127);
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
        ;
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

static bool write_small_file(const char *path, const char *value)
{
    FILE *file = fopen(path, "w");
    if (!file)
        return false;
    bool ok = fputs(value, file) >= 0 && fputc('\n', file) != EOF;
    if (fclose(file) != 0)
        ok = false;
    return ok;
}

bool owp_apply_power_profile(bool power_saver)
{
    if (!owp_system_mode())
        return false;

    bool applied = false;
    char *const profile_args[] = {
        (char *)"powerprofilesctl", (char *)"set",
        power_saver ? (char *)"power-saver" : (char *)"balanced", NULL
    };
    if (run_program("powerprofilesctl", profile_args))
        applied = true;

    /* Some minimal images ship without power-profiles-daemon.  The cpufreq
     * governor still gives a real, immediate reduction in power draw. */
    const char *governor = power_saver ? "powersave" : "schedutil";
    for (int cpu = 0; cpu < 16; ++cpu) {
        char path[256];
        snprintf(path, sizeof(path),
                 "/sys/devices/system/cpu/cpu%d/cpufreq/scaling_governor", cpu);
        if (write_small_file(path, governor))
            applied = true;
    }
    return applied;
}

bool owp_has_v4l2_camera(void)
{
    for (int index = 0; index < 4; ++index) {
        char path[64];
        snprintf(path, sizeof(path), "/dev/video%d", index);
        int fd = open(path, O_RDWR | O_NONBLOCK);
        if (fd < 0)
            fd = open(path, O_RDONLY | O_NONBLOCK);
        if (fd < 0)
            continue;

        struct v4l2_capability cap;
        memset(&cap, 0, sizeof(cap));
        bool usable = false;
        if (ioctl(fd, VIDIOC_QUERYCAP, &cap) == 0) {
            unsigned int capabilities = cap.capabilities;
            if (capabilities & V4L2_CAP_DEVICE_CAPS)
                capabilities = cap.device_caps;
            usable = (capabilities & V4L2_CAP_VIDEO_CAPTURE) != 0;
        }
        close(fd);
        if (usable)
            return true;
    }
    return false;
}

bool owp_storage_info(const char *path, unsigned long long *total_bytes,
                      unsigned long long *free_bytes,
                      unsigned long long *available_bytes)
{
    struct statvfs info;
    if (statvfs(path && path[0] ? path : "/", &info) != 0)
        return false;
    const unsigned long long fragment = (unsigned long long)info.f_frsize;
    if (total_bytes)
        *total_bytes = (unsigned long long)info.f_blocks * fragment;
    if (free_bytes)
        *free_bytes = (unsigned long long)info.f_bfree * fragment;
    if (available_bytes)
        *available_bytes = (unsigned long long)info.f_bavail * fragment;
    return true;
}
