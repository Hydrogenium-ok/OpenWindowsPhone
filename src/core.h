/* Low-level POSIX/Linux helpers for the OWP Metro Shell.
 *
 * This module is deliberately written in plain C11: it has no Qt dependency
 * and owns all filesystem, pseudo-terminal and /proc//sys access.  The C++
 * SystemLauncher object is only a thin QML-facing wrapper around it.
 */
#ifndef OWP_CORE_H
#define OWP_CORE_H

#include <stdbool.h>
#include <stddef.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    char *name;
    char *path;
    bool is_dir;
    long long size;
    long long mtime;
} owp_dir_entry;

typedef struct {
    owp_dir_entry *entries;
    size_t count;
} owp_dir_list;

/* Memory returned by this module must be released with owp_free(). */
void owp_free(void *ptr);

char *owp_home_dir(void);
/* Expands a leading ~ and simple $VAR / ${VAR} references. */
char *owp_expand_path(const char *path);

char *owp_read_text_file(const char *path, size_t max_bytes);
bool owp_write_file_atomic(const char *path, const char *data, size_t length);
bool owp_mkdir_p(const char *path);
bool owp_path_exists(const char *path);
bool owp_delete_path(const char *path);
bool owp_create_folder(const char *parent, const char *name);

owp_dir_list *owp_list_directory(const char *path);
void owp_dir_list_free(owp_dir_list *list);
/* Returns a malloc'ed human-readable size such as "12.3 MB". */
char *owp_format_size(long long size);

/* ---------------------------------------------------------------- terminal */
typedef struct owp_pty owp_pty;

owp_pty *owp_pty_create(const char *cwd);
void owp_pty_destroy(owp_pty *pty);
int owp_pty_fd(const owp_pty *pty);
pid_t owp_pty_pid(const owp_pty *pty);
ssize_t owp_pty_read(owp_pty *pty, void *buffer, size_t size);
ssize_t owp_pty_write(owp_pty *pty, const char *data, size_t size);
int owp_pty_send_sigint(owp_pty *pty);
int owp_pty_change_dir(owp_pty *pty, const char *path);

/* --------------------------------------------------------- system details */
/* Returns -1 when no battery is present. */
int owp_battery_percent(void);
/* True when a real battery exists in /sys/class/power_supply. */
bool owp_battery_present(void);
/* True while charging (or full); desktop hosts without a battery report true. */
bool owp_battery_charging(void);
char *owp_battery_status(void);
char *owp_memory_info(void);
char *owp_cpu_info(void);

/* ----------------------------------------------------- power / hardware */
/* Applies a real Linux power profile: powerprofilesctl plus the cpufreq
 * scaling governor.  Returns false on a desktop host where the shell must not
 * touch the host's power management. */
bool owp_apply_power_profile(bool power_saver);
/* Probes /dev/video0..3 with VIDIOC_QUERYCAP for a video-capture device. */
bool owp_has_v4l2_camera(void);
/* statvfs() for the filesystem containing path.  All values are bytes and
 * any of the out pointers may be NULL. */
bool owp_storage_info(const char *path, unsigned long long *total_bytes,
                      unsigned long long *free_bytes,
                      unsigned long long *available_bytes);

#ifdef __cplusplus
}
#endif

#endif /* OWP_CORE_H */
