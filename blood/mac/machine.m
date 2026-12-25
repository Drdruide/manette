// What only Mach, IOKit and a terminal of its own give: the processor's ticks, the memory in use,
// the disks' bytes, the graphics' load, the Mac's power and battery, and `nettop`. Called from
// Manette's Blood code (machine.blood, nettop.blood), which makes figures of these counters, from
// any thread: what is kept from one call to the next is kept under a lock.

#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/ps/IOPowerSources.h>
#include <errno.h>
#include <fcntl.h>
#include <mach/mach.h>
#include <notify.h>
#include <os/lock.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include <util.h>

// The port the kernel answers about the Mac on: each call for it takes a new right to it, so it is
// asked once.
static mach_port_t this_host(void) {
    static mach_port_t host = MACH_PORT_NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        host = mach_host_self();
    });
    return host;
}

// Held by each function below that keeps something from one call to the next.
static os_unfair_lock kept = OS_UNFAIR_LOCK_INIT;

// Each core's ticks since the Mac started, four numbers a core: user, system, idle, nice. Returns
// how many cores there are; `ticks` holds the first `room / 4` of them.
int32_t manette_core_ticks(uint32_t *ticks, uint64_t room) {
    natural_t cores = 0;
    processor_info_array_t info = NULL;
    mach_msg_type_number_t count = 0;
    if (host_processor_info(this_host(), PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) != KERN_SUCCESS) {
        return 0;
    }
    for (uint64_t at = 0; at < count && at < room; at++) {
        ticks[at] = (uint32_t)info[at];
    }
    vm_deallocate(mach_task_self(), (vm_address_t)info, count * sizeof(integer_t));
    return (int32_t)cores;
}

// "Memory Used" as Activity Monitor counts it, in bytes: the apps' memory, the wired and the
// compressed. 0 when macOS does not say.
uint64_t manette_memory_used(void) {
    vm_statistics64_data_t stats;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(this_host(), HOST_VM_INFO64, (host_info64_t)&stats, &count) != KERN_SUCCESS) {
        return 0;
    }
    uint64_t internal = stats.internal_page_count;
    uint64_t purgeable = stats.purgeable_count;
    uint64_t apps = internal > purgeable ? internal - purgeable : 0;
    return (apps + stats.wire_count + stats.compressor_page_count) * (uint64_t)getpagesize();
}

// A number of a dictionary of the registry, -1 when it has none by that name.
static int64_t number_in(NSDictionary *dictionary, NSString *key) {
    if (![dictionary isKindOfClass:NSDictionary.class]) {
        return -1;
    }
    NSNumber *number = dictionary[key];
    return [number isKindOfClass:NSNumber.class] ? number.longLongValue : -1;
}

static id property(io_registry_entry_t entry, NSString *key) {
    return CFBridgingRelease(IORegistryEntryCreateCFProperty(entry, (__bridge CFStringRef)key, kCFAllocatorDefault, 0));
}

// Whether a disk is a file's (a disk image): the device it hangs from says how it is connected,
// `Apple Fabric` or `USB` for a real one, `Virtual Interface` for an image.
static BOOL is_image(io_registry_entry_t entry) {
    NSDictionary *device = CFBridgingRelease(IORegistryEntrySearchCFProperty(entry, kIOServicePlane, CFSTR("Protocol Characteristics"), kCFAllocatorDefault, kIORegistryIterateRecursively | kIORegistryIterateParents));
    return [device isKindOfClass:NSDictionary.class] && [device[@"Physical Interconnect"] isEqual:@"Virtual Interface"];
}

// Bytes read and written by every real disk since the Mac started; 0 when there is none to read.
// A disk image mounted is a disk too, and its bytes are read from the disk its file is on, where
// they are counted already.
int32_t manette_disk_bytes(uint64_t *read, uint64_t *written) {
    @autoreleasepool {
        // Whether each disk is an image's, by registry entry: asked once for each.
        static NSDictionary<NSNumber *, NSNumber *> *images = nil;
        io_iterator_t disks = 0;
        if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &disks) != KERN_SUCCESS) {
            return 0;
        }
        os_unfair_lock_lock(&kept);
        NSDictionary<NSNumber *, NSNumber *> *known = images;
        os_unfair_lock_unlock(&kept);
        NSMutableDictionary<NSNumber *, NSNumber *> *seen = [NSMutableDictionary dictionary];
        int32_t found = 0;
        *read = 0;
        *written = 0;
        for (io_object_t disk = IOIteratorNext(disks); disk != 0; disk = IOIteratorNext(disks)) {
            uint64_t entry = 0;
            if (IORegistryEntryGetRegistryEntryID(disk, &entry) == KERN_SUCCESS) {
                NSNumber *image = known[@(entry)] ?: @(is_image(disk));
                seen[@(entry)] = image;
                NSDictionary *stats = image.boolValue ? nil : property(disk, @"Statistics");
                if (stats != nil) {
                    *read += (uint64_t)MAX(number_in(stats, @"Bytes (Read)"), 0);
                    *written += (uint64_t)MAX(number_in(stats, @"Bytes (Write)"), 0);
                    found += 1;
                }
            }
            IOObjectRelease(disk);
        }
        IOObjectRelease(disks);
        os_unfair_lock_lock(&kept);
        images = seen;
        os_unfair_lock_unlock(&kept);
        return found;
    }
}

// The graphics processor: the percent of it at work and how many cores it has, -1 for what it does
// not say. Of a Mac with two, the busier. 0 when there is none.
int32_t manette_graphics(int32_t *percent, int32_t *cores) {
    @autoreleasepool {
        io_iterator_t chips = 0;
        if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &chips) != KERN_SUCCESS) {
            return 0;
        }
        int32_t found = 0;
        *percent = -1;
        *cores = -1;
        for (io_object_t chip = IOIteratorNext(chips); chip != 0; chip = IOIteratorNext(chips)) {
            int64_t busy = number_in(property(chip, @"PerformanceStatistics"), @"Device Utilization %");
            NSNumber *count = property(chip, @"gpu-core-count");
            if (found == 0 || busy > *percent) {
                *percent = (int32_t)MIN(busy, 100);
            }
            if ([count isKindOfClass:NSNumber.class] && *cores < 0) {
                *cores = count.intValue;
            }
            found += 1;
            IOObjectRelease(chip);
        }
        IOObjectRelease(chips);
        return found;
    }
}

// `SMCKeyData_t`, the one structure the Mac's controller takes and gives: 80 bytes, of which these.
typedef struct {
    uint32_t key;
    uint8_t before_size[24];
    uint32_t size;
    uint32_t kind;
    uint8_t before_result[4];
    uint8_t result;
    uint8_t status;
    uint8_t command;
    uint8_t before_bytes[5];
    uint8_t bytes[32];
} ControllerCall;
_Static_assert(sizeof(ControllerCall) == 80, "the controller's structure is 80 bytes");
_Static_assert(offsetof(ControllerCall, size) == 28 && offsetof(ControllerCall, kind) == 32, "a key's size and type");
_Static_assert(offsetof(ControllerCall, result) == 40 && offsetof(ControllerCall, command) == 42, "the call and its result");
_Static_assert(offsetof(ControllerCall, bytes) == 48, "a key's bytes");

static BOOL ask_controller(io_connect_t controller, uint8_t command, uint32_t size, ControllerCall *answer) {
    ControllerCall call = {.key = 'PSTR', .size = size, .command = command};
    size_t room = sizeof(ControllerCall);
    memset(answer, 0, sizeof(*answer));
    return IOConnectCallStructMethod(controller, 2, &call, sizeof(call), answer, &room) == KERN_SUCCESS && answer->result == 0;
}

// What the whole Mac draws, in watts, as its controller's sensor measures it (`PSTR`, "system total
// power"): from the wall or the battery, the screen and what is plugged in included. It follows
// within seconds, where the battery's gauge takes a reading a minute. 0 where there is no sensor.
// Called with the lock held: one connection to the controller serves them all.
static double sensor_watts(void) {
    enum { READ_BYTES = 5, READ_INFO = 9 };
    static io_connect_t controller = 0;
    static BOOL looked = NO;
    ControllerCall answer;
    if (!looked) {
        looked = YES;
        io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
        if (service != 0) {
            if (IOServiceOpen(service, mach_task_self(), 0, &controller) != KERN_SUCCESS) {
                controller = 0;
            }
            IOObjectRelease(service);
        }
        // A sensor of another type than a float is not Apple silicon's.
        if (controller != 0 && !(ask_controller(controller, READ_INFO, 0, &answer) && answer.kind == 'flt ' && answer.size == 4)) {
            IOServiceClose(controller);
            controller = 0;
        }
    }
    float watts = 0;
    if (controller != 0 && ask_controller(controller, READ_BYTES, 4, &answer)) {
        memcpy(&watts, answer.bytes, sizeof(watts));
    }
    return watts;
}

// Watts the whole Mac draws, as the battery's gauge measured them at its last reading: for a laptop
// whose controller has no sensor of it. The gauge gives the load either sign.
static double gauge_watts(void) {
    io_service_t battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    if (battery == 0) {
        return 0;
    }
    NSDictionary *telemetry = property(battery, @"PowerTelemetryData");
    IOObjectRelease(battery);
    NSNumber *load = [telemetry isKindOfClass:NSDictionary.class] ? telemetry[@"SystemLoad"] : nil;
    return [load isKindOfClass:NSNumber.class] ? fabs(load.doubleValue) / 1000 : 0;
}

// Watts the whole Mac draws, measured; 0 when nothing measures them.
double manette_watts(void) {
    @autoreleasepool {
        os_unfair_lock_lock(&kept);
        double watts = sensor_watts();
        os_unfair_lock_unlock(&kept);
        // A Mac draws less than a kilowatt: anything else is not a reading.
        return watts > 0 && watts < 1000 ? watts : gauge_watts();
    }
}

// Whether anything changed of a power source since the last call; 1 at the first one, and always
// where macOS does not tell.
int32_t manette_battery_changed(void) {
    static int token = NOTIFY_TOKEN_INVALID;
    int changed = 1;
    os_unfair_lock_lock(&kept);
    if (token == NOTIFY_TOKEN_INVALID && notify_register_check(kIOPSNotifyAnyPowerSource, &token) != NOTIFY_STATUS_OK) {
        token = NOTIFY_TOKEN_INVALID;
    } else if (notify_check(token, &changed) != NOTIFY_STATUS_OK) {
        changed = 1;
    }
    os_unfair_lock_unlock(&kept);
    return changed != 0;
}

// The Mac's own battery (not a UPS plugged into it) as macOS shows it in its menu: its charge in
// percent, whether it is plugged in and charging, and the minutes macOS reckons it has left, -1
// while it is plugged in or macOS works its estimate out. 0 on a Mac without a battery.
int32_t manette_battery(int32_t *percent, int32_t *plugged, int32_t *charging, int32_t *minutes) {
    @autoreleasepool {
        id info = CFBridgingRelease(IOPSCopyPowerSourcesInfo());
        NSArray *sources = info == nil ? nil : CFBridgingRelease(IOPSCopyPowerSourcesList((__bridge CFTypeRef)info));
        for (id source in sources) {
            NSDictionary *said = (__bridge NSDictionary *)IOPSGetPowerSourceDescription((__bridge CFTypeRef)info, (__bridge CFTypeRef)source);
            NSNumber *present = said[@"Is Present"];
            if (![said[@"Type"] isEqual:@"InternalBattery"] || (present != nil && !present.boolValue)) {
                continue;
            }
            int64_t current = number_in(said, @"Current Capacity");
            int64_t most = number_in(said, @"Max Capacity");
            if (current < 0) {
                continue;
            }
            *percent = (int32_t)MIN(current * 100 / (most > 0 ? most : 100), 100);
            *plugged = ![said[@"Power Source State"] isEqual:@"Battery Power"];
            *charging = [said[@"Is Charging"] boolValue];
            int64_t left = number_in(said, @"Time to Empty");
            *minutes = !*plugged && left > 0 ? (int32_t)left : -1;
            return 1;
        }
        return 0;
    }
}

// Starts `nettop`, which says every `seconds` what each process moved on the network, and returns
// the end of its terminal to read it from; -1 when it cannot. `pid` is its process.
//
// It writes to a terminal of its own: to a pipe it would keep its lines until it had 4 KB of them,
// several readings late. That terminal is its controlling one, so that macOS ends it when this app
// goes, however it goes. It is kept to the `utility` quality of service, on the efficiency cores.
int32_t manette_nettop_start(uint32_t seconds, int32_t *pid) {
    char every[16];
    snprintf(every, sizeof(every), "%u", seconds);
    // By process (-P), what moved since the last sample (-d), in plain numbers (-x), for ever
    // (-L 0), on the interfaces that are not the loopback and on none in particular (a VPN's),
    // without asking the network the name of each address (-n).
    char *const arguments[] = {"/usr/sbin/taskpolicy", "-c", "utility", "/usr/bin/nettop", "-P", "-d", "-x", "-n", "-L", "0", "-s", every, "-t", "external", "-t", "undefined", "-J", "time,bytes_in,bytes_out", NULL};
    char *const environment[] = {NULL};
    int ours = -1;
    int theirs = -1;
    if (openpty(&ours, &theirs, NULL, NULL, NULL) != 0) {
        return -1;
    }
    // Neither end is left open in another program started by this app: with this end closed here
    // alone, its going closes the terminal. This end does not wait.
    fcntl(ours, F_SETFD, FD_CLOEXEC);
    fcntl(theirs, F_SETFD, FD_CLOEXEC);
    fcntl(ours, F_SETFL, O_NONBLOCK);
    pid_t child = fork();
    if (child == 0) {
        // Between `fork` and `exec`, only calls safe there. A session of its own, the terminal its
        // controlling one: closed, macOS hangs `nettop` up. It listens to its input for keys: the
        // terminal's, where none is ever typed; an input always at its end would keep it turning.
        if (setsid() == -1 || ioctl(theirs, TIOCSCTTY, 0) == -1 || dup2(theirs, STDIN_FILENO) == -1 || dup2(theirs, STDOUT_FILENO) == -1) {
            _exit(127);
        }
        int nowhere = open("/dev/null", O_WRONLY);
        if (nowhere != -1) {
            dup2(nowhere, STDERR_FILENO);
        }
        sigset_t none;
        sigemptyset(&none);
        sigprocmask(SIG_SETMASK, &none, NULL);
        execve(arguments[0], arguments, environment);
        _exit(127);
    }
    close(theirs);
    if (child < 0) {
        close(ours);
        return -1;
    }
    *pid = child;
    return ours;
}

// Reads what `nettop` has written: how many bytes, 0 once it has ended, -1 when there is nothing
// more for now. Its lines are written one after the other: after some were read, `wait` for more
// up to 2 ms, for the end of a sample on its way.
int32_t manette_nettop_read(int32_t terminal, uint8_t *said, uint64_t room, int32_t wait) {
    for (;;) {
        ssize_t count = read(terminal, said, room);
        if (count >= 0) {
            return (int32_t)count;
        }
        if (errno == EINTR) {
            continue;
        }
        if (errno != EAGAIN) {
            return 0;
        }
        struct pollfd more = {.fd = terminal, .events = POLLIN};
        if (!wait || poll(&more, 1, 2) <= 0) {
            return -1;
        }
        wait = 0;
    }
}

// Ends `nettop` and waits for it.
void manette_nettop_stop(int32_t terminal, int32_t pid) {
    close(terminal);
    if (pid > 1) {
        kill(pid, SIGKILL);
        while (waitpid(pid, NULL, 0) == -1 && errno == EINTR) {
        }
    }
}
