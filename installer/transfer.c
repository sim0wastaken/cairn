#include <libmtp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>

static LIBMTP_mtpdevice_t *device;
static uint32_t storage;

static void close_device(void) {
    if (device) LIBMTP_Release_Device(device);
}

static void fail(const char *error) {
    puts(error);
    exit(1);
}

static uint32_t lookup(uint32_t parent, const char *name) {
    LIBMTP_Clear_Errorstack(device);
    LIBMTP_file_t *entry = LIBMTP_Get_Files_And_Folders(device, storage, parent);
    if (LIBMTP_Get_Errorstack(device)) fail("Close Garmin Express and retry. Cairn could not read the watch folders.");
    uint32_t id = 0;
    while (entry) {
        if (entry->filename && !strcasecmp(entry->filename, name)) {
            if (id) fail("More than one file matches. Check the watch folder.");
            id = entry->item_id;
        }
        LIBMTP_file_t *next = entry->next;
        LIBMTP_destroy_file_t(entry);
        entry = next;
    }
    return id;
}

static uint32_t unfinished;

static void discard_partial(void) {
    if (unfinished && unfinished != UINT32_MAX && device) LIBMTP_Delete_Object(device, unfinished);
}

static FILE *download(uint32_t id) {
    FILE *file = tmpfile();
    if (!id || !file || LIBMTP_Get_File_To_File_Descriptor(device, id, fileno(file), NULL, NULL))
        fail("USB read failed. Check the cable and MTP mode.");
    rewind(file);
    return file;
}

static int matches(uint32_t id, const char *path) {
    FILE *local = fopen(path, "rb");
    FILE *remote = download(id);
    if (!local) fail("A program file is missing.");
    int a, b;
    do {
        a = fgetc(local);
        b = fgetc(remote);
    } while (a == b && a != EOF);
    int ok = a == b && !ferror(local) && !ferror(remote);
    fclose(local);
    fclose(remote);
    return ok;
}

typedef struct {
    const char *name;
    const unsigned char uuid[16];
    const char *path;
    off_t size;
    uint32_t existing;
} Package;

static void verify_identity(FILE *file, const Package *pkg) {
    unsigned char header[67];
    // This Connect IQ build embeds the application UUID at byte 51.
    if (!file || fread(header, 1, sizeof(header), file) != sizeof(header) || memcmp(header + 51, pkg->uuid, 16))
        fail("Unknown Garmin program. Installation stopped.");
    rewind(file);
}

static void preserve_existing(const Package *pkg) {
    uint32_t id = pkg->existing;
    FILE *remote = download(id);
    verify_identity(remote, pkg);
    char backup[PATH_MAX];
    const char *home = getenv("HOME");
    if (!home || snprintf(backup, sizeof(backup), "%s/Library/Application Support/Cairn/backup-XXXXXX.prg", home) >= (int)sizeof(backup))
        fail("Backup folder unavailable.");
    int fd = mkstemps(backup, 4);
    if (fd < 0) fail("Could not create a backup on this Mac.");
    char buf[8192];
    size_t n;
    while ((n = fread(buf, 1, sizeof(buf), remote))) {
        if (write(fd, buf, n) != (ssize_t)n) fail("Backup incomplete. Nothing was replaced.");
    }
    if (ferror(remote) || fsync(fd) || close(fd) || !matches(id, backup))
        fail("Backup verification failed. Nothing was replaced.");
    fclose(remote);
}

static void install(uint32_t apps, const Package *pkg) {
    LIBMTP_file_t *file = LIBMTP_new_file_t();
    if (!file) fail("Out of memory.");
    file->parent_id = apps;
    file->storage_id = storage;
    file->filename = strdup(pkg->name);
    if (!file->filename) fail("Out of memory.");
    file->filesize = pkg->size;
    file->filetype = LIBMTP_FILETYPE_UNKNOWN;
    if (pkg->existing && LIBMTP_Delete_Object(device, pkg->existing))
        fail("Could not replace the previous version.");
    int failed = LIBMTP_Send_File_From_File(device, pkg->path, file, NULL, NULL);
    unfinished = file->item_id;
    LIBMTP_destroy_file_t(file);
    if (failed || !unfinished || unfinished == UINT32_MAX) fail("Transfer failed. Reconnect your Garmin and try again.");
    if (!matches(unfinished, pkg->path)) fail("Verification failed. Reconnect your Garmin and try again.");
    unfinished = 0;
}

int main(int argc, char **argv) {
    if (argc != 2 + CAIRN_SKI) fail("Unexpected Garmin programs for this build.");
    Package packages[] = {
        { .name = "SIMO.PRG", .uuid = {0x0d,0x4f,0xb9,0x0d,0xe1,0x0c,0x43,0x05,
            0x92,0xe3,0xa8,0x5d,0x40,0x5a,0x36,0xc5}, .path = argv[1] },
        { .name = "SIMOSKI.PRG", .uuid = {0xfb,0xe4,0x71,0xa8,0xd5,0x2c,0x49,0x4d,
            0xa0,0xae,0x97,0x59,0x73,0x03,0xa8,0x6e}, .path = argv[2] }
    };
    const size_t count_packages = 1 + CAIRN_SKI;
    for (size_t i = 0; i < count_packages; ++i) {
        struct stat prg;
        if (stat(packages[i].path, &prg) || !S_ISREG(prg.st_mode) || prg.st_size < 1024)
            fail("Invalid Garmin program.");
        FILE *file = fopen(packages[i].path, "rb");
        verify_identity(file, &packages[i]);
        fclose(file);
        packages[i].size = prg.st_size;
    }
    LIBMTP_Init();
    LIBMTP_raw_device_t *devices = NULL, *watch = NULL;
    int count = 0;
    LIBMTP_Detect_Raw_Devices(&devices, &count);
    for (int i = 0; devices && i < count; ++i) {
        if (devices[i].device_entry.vendor_id != 0x091e) continue;
        if (watch) fail("Connect one Garmin at a time.");
        watch = &devices[i];
    }
    if (!watch) fail("No Garmin in file transfer mode. Set USB mode to MTP, reconnect the cable and accept file transfer on your watch.");
    device = LIBMTP_Open_Raw_Device_Uncached(watch);
    free(devices);
    if (!device) fail("Watch busy. Quit Garmin Express and any other USB apps.");
    atexit(close_device);
    atexit(discard_partial);
    if (LIBMTP_Get_Storage(device, LIBMTP_STORAGE_SORTBY_NOTSORTED) < 0)
        fail("Cannot read watch storage.");

    uint32_t folder = 0;
    for (LIBMTP_devicestorage_t *s = device->storage; s; s = s->next) {
        storage = s->id;
        folder = lookup(LIBMTP_FILES_AND_FOLDERS_ROOT, "GARMIN");
        if (folder) break;
    }
    if (!folder) fail("GARMIN folder missing.");
    FILE *xml = download(lookup(folder, "GarminDevice.xml"));
    char header[8193] = {0};
    size_t size = fread(header, 1, sizeof(header) - 1, xml);
    fclose(xml);
    const char *models[] = { CAIRN_MODELS, NULL };
    char *model = strstr(header, "<Model>");
    char *end = model ? strstr(model, "</Model>") : NULL;
    if (!size || !end) fail("Could not identify your Garmin. Nothing was copied.");
    *end = 0;
    size_t index = 0;
    while (models[index] && !strstr(model, models[index])) ++index;
    if (!models[index]) fail("This build is for another Garmin model. Nothing was copied.");

    uint32_t apps = lookup(folder, "APPS");
    if (!apps) fail("GARMIN/APPS folder missing.");
    Package legacy = packages[1];
    legacy.existing = CAIRN_SKI ? lookup(apps, "T3SKI.PRG") : 0;
    if (legacy.existing) preserve_existing(&legacy);
    for (size_t i = 0; i < count_packages; ++i) {
        Package *pkg = &packages[i];
        pkg->existing = lookup(apps, pkg->name);
        if (!pkg->existing) continue;
        if (matches(pkg->existing, pkg->path)) { pkg->size = 0; continue; }
        preserve_existing(pkg);
    }
    for (size_t i = 0; i < count_packages; ++i) {
        if (packages[i].size) install(apps, &packages[i]);
    }
    // Leave the previous field in place until both new programs pass read-back.
    if (legacy.existing && (lookup(apps, "T3SKI.PRG") != legacy.existing ||
        LIBMTP_Delete_Object(device, legacy.existing) || lookup(apps, "T3SKI.PRG")))
        fail("New files verified. Reconnect your watch and retry to remove the old data field.");
    puts(CAIRN_SKI ? "Both programs verified. Unplug your watch and check that Cairn Ski is on your Ski data screen."
                   : "Cairn verified. Unplug your watch and open Cairn.");
    return 0;
}
