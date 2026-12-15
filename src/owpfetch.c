#define _GNU_SOURCE
#include "owpfetch.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysinfo.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>
#include <stdbool.h>

static const char *skip_ws(const char *value)
{
    while (value && (*value == ' ' || *value == '\t'))
        ++value;
    return value ? value : "";
}

static void trim_newline(char *value)
{
    if (!value)
        return;
    size_t len = strlen(value);
    while (len > 0 && (value[len - 1] == '\n' || value[len - 1] == '\r')) {
        value[--len] = '\0';
    }
}

static char *read_first_line(const char *path)
{
    FILE *file = fopen(path, "r");
    if (!file)
        return NULL;
    char buf[512];
    if (!fgets(buf, sizeof(buf), file)) {
        fclose(file);
        return NULL;
    }
    fclose(file);
    trim_newline(buf);
    return strdup(buf);
}

static char *read_os_name(void)
{
    FILE *file = fopen("/etc/os-release", "r");
    if (!file)
        return strdup("OWP Metro Linux");
    char line[512];
    char pretty[256] = {0};
    char name[256] = {0};
    while (fgets(line, sizeof(line), file)) {
        trim_newline(line);
        if (strncmp(line, "PRETTY_NAME=", 12) == 0) {
            const char *v = line + 12;
            if (*v == '"')
                ++v;
            snprintf(pretty, sizeof(pretty), "%s", v);
            size_t l = strlen(pretty);
            if (l > 0 && pretty[l - 1] == '"')
                pretty[l - 1] = '\0';
        } else if (strncmp(line, "NAME=", 5) == 0) {
            const char *v = line + 5;
            if (*v == '"')
                ++v;
            snprintf(name, sizeof(name), "%s", v);
            size_t l = strlen(name);
            if (l > 0 && name[l - 1] == '"')
                name[l - 1] = '\0';
        }
    }
    fclose(file);
    if (pretty[0])
        return strdup(pretty);
    if (name[0])
        return strdup(name);
    return strdup("OWP Metro Linux");
}

static char *read_cpu_model(void)
{
    FILE *file = fopen("/proc/cpuinfo", "r");
    if (!file)
        return strdup("Unknown CPU");
    char line[512];
    char model[256] = {0};
    while (fgets(line, sizeof(line), file)) {
        trim_newline(line);
        const char *p = NULL;
        if (strncmp(line, "model name", 10) == 0)
            p = strchr(line, ':');
        else if (strncmp(line, "Hardware", 8) == 0)
            p = strchr(line, ':');
        else if (strncmp(line, "Processor", 9) == 0)
            p = strchr(line, ':');
        if (p) {
            snprintf(model, sizeof(model), "%s", skip_ws(p + 1));
            if (model[0])
                break;
        }
    }
    fclose(file);
    if (!model[0])
        return strdup("Unknown CPU");
    /* Collapse repeated spaces a bit. */
    char out[256];
    size_t j = 0;
    bool space = false;
    for (size_t i = 0; model[i] && j + 1 < sizeof(out); ++i) {
        unsigned char c = (unsigned char)model[i];
        if (c == ' ' || c == '\t') {
            if (!space) {
                out[j++] = ' ';
                space = true;
            }
        } else {
            out[j++] = (char)c;
            space = false;
        }
    }
    while (j > 0 && out[j - 1] == ' ')
        --j;
    out[j] = '\0';
    return strdup(out[0] ? out : "Unknown CPU");
}

static void format_uptime(char *buf, size_t size, long seconds)
{
    if (seconds < 0)
        seconds = 0;
    long days = seconds / 86400;
    long hours = (seconds % 86400) / 3600;
    long mins = (seconds % 3600) / 60;
    if (days > 0)
        snprintf(buf, size, "%ldd %ldh %ldm", days, hours, mins);
    else if (hours > 0)
        snprintf(buf, size, "%ldh %ldm", hours, mins);
    else
        snprintf(buf, size, "%ldm", mins);
}

static void format_bytes_human(char *buf, size_t size, unsigned long long bytes)
{
    const double gib = 1024.0 * 1024.0 * 1024.0;
    const double mib = 1024.0 * 1024.0;
    if ((double)bytes >= gib)
        snprintf(buf, size, "%.1f GiB", (double)bytes / gib);
    else
        snprintf(buf, size, "%.0f MiB", (double)bytes / mib);
}

static const char *detect_waydroid(void)
{
    /* Check common indicators without spawning slow commands. */
    if (access("/run/waydroid-container.pid", F_OK) == 0)
        return "Active";
    if (access("/var/lib/waydroid/waydroid.prop", F_OK) == 0)
        return "Ready";
    if (access("/var/lib/waydroid", F_OK) == 0)
        return "Ready";
    return "Not installed";
}

void owp_fetch_print(FILE *out)
{
    if (!out)
        out = stdout;

    struct utsname uts;
    const char *kernel = "Unknown";
    char kernel_buf[256] = {0};
    if (uname(&uts) == 0) {
        snprintf(kernel_buf, sizeof(kernel_buf), "%s %s", uts.sysname, uts.release);
        kernel = kernel_buf;
    }

    struct sysinfo si;
    unsigned long long total_ram = 0;
    unsigned long long used_ram = 0;
    char uptime_buf[64] = "unknown";
    if (sysinfo(&si) == 0) {
        total_ram = (unsigned long long)si.totalram * (unsigned long long)si.mem_unit;
        unsigned long long free_ram =
            (unsigned long long)(si.freeram + si.bufferram + si.sharedram) * (unsigned long long)si.mem_unit;
        if (total_ram > free_ram)
            used_ram = total_ram - free_ram;
        else
            used_ram = total_ram - (unsigned long long)si.freeram * (unsigned long long)si.mem_unit;
        format_uptime(uptime_buf, sizeof(uptime_buf), (long)si.uptime);
    }

    char ram_buf[96] = "Unknown";
    if (total_ram > 0) {
        char used_h[32];
        char total_h[32];
        format_bytes_human(used_h, sizeof(used_h), used_ram);
        format_bytes_human(total_h, sizeof(total_h), total_ram);
        snprintf(ram_buf, sizeof(ram_buf), "%s / %s", used_h, total_h);
    }

    char *os_name = read_os_name();
    char *cpu = read_cpu_model();
    const char *waydroid = detect_waydroid();

    /* ANSI colors: solid cyan/blue Metro tiles.  The logo uses foreground
     * block glyphs (U+2588) instead of coloured spaces, because many
     * terminals (including the built-in QML terminal) do not paint ANSI
     * background colours; the blocks are always visible. */
    const char *tile_cyan = "\033[96m";    /* bright cyan foreground */
    const char *tile_blue = "\033[94m";    /* bright blue foreground */
    const char *label = "\033[1;37m";
    const char *accent = "\033[96m";
    const char *reset = "\033[0m";
    const char *dim = "\033[0;37m";

    /* Asymmetric solid Metro grid, 19 columns wide, 1-space gaps:
     *   [ 10x5 cyan ] [ 8x2 blue ]
     *                 [ 8x3 blue ]  (1-row gap between right tiles)
     *   [ 10x3 cyan ]               (1-row gap below left tile)
     */
    const char *left_rows[9] = {
        "██████████",
        "██████████",
        "██████████",
        "██████████",
        "██████████",
        NULL,
        "██████████",
        "██████████",
        "██████████",
    };
    const char *left_bg[9] = {
        tile_cyan, tile_cyan, tile_cyan, tile_cyan, tile_cyan,
        NULL,
        tile_cyan, tile_cyan, tile_cyan,
    };
    const char *right_rows[9] = {
        "████████",
        "████████",
        NULL,
        "████████",
        "████████",
        "████████",
        NULL,
        NULL,
        NULL,
    };
    const char *right_bg[9] = {
        tile_blue, tile_blue,
        NULL,
        tile_blue, tile_blue, tile_blue,
        NULL, NULL, NULL,
    };

    const char *info_labels[] = {
        "OS",
        "Shell",
        "Kernel",
        "Uptime",
        "CPU",
        "RAM",
        "Waydroid",
        NULL
    };
    const char *info_values[8] = {0};
    info_values[0] = os_name ? os_name : "OWP Metro Linux";
    info_values[1] = "OWP Metro Shell v1.1.0 (C11 / C++17 + Qt 6)";
    info_values[2] = kernel;
    info_values[3] = uptime_buf;
    info_values[4] = cpu ? cpu : "Unknown CPU";
    info_values[5] = ram_buf;
    info_values[6] = waydroid;
    info_values[7] = NULL;

    int logo_lines = (int)(sizeof(left_rows) / sizeof(left_rows[0]));
    int info_count = 7;

    /* Print header line */
    fprintf(out, "\n");

    for (int i = 0; i < logo_lines; ++i) {
        fprintf(out, "  ");

        /* Left column tile row */
        if (left_rows[i])
            fprintf(out, "%s%s%s",
                    left_bg[i], left_rows[i], reset);
        else
            fprintf(out, "          ");

        /* 1-column gap */
        fprintf(out, " ");

        /* Right column tile row (blank if the tile does not cover this row) */
        if (right_rows[i])
            fprintf(out, "%s%s%s",
                    right_bg[i], right_rows[i], reset);
        else
            fprintf(out, "        ");

        /* Right-aligned info text, one label per logo row */
        if (i < info_count) {
            fprintf(out, "   %s%s%s: %s%s%s",
                    label, info_labels[i], reset,
                    (i == 0 || i == 1) ? accent : dim,
                    info_values[i], reset);
        }
        fprintf(out, "\n");
    }

    /* Color palette dots under the logo */
    fprintf(out, "  %-21s   ", "");
    for (int i = 0; i < 8; ++i)
        fprintf(out, "\033[4%dm   %s", i, reset);
    fprintf(out, "\n\n");

    free(os_name);
    free(cpu);
}
