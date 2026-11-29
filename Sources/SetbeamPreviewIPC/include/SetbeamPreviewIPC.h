// MIT, like the rest of Setbeam.
#pragma once

#include <IOSurface/IOSurface.h>
#include <mach/mach.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdint.h>
#include <sys/types.h>

enum { SBPreviewSurfaceLimit = 8, SBPreviewRegistrationSlot = 2 };
enum { SBPreviewGrant = 1, SBPreviewRelease = 2 };
enum { SBPreviewDemand = 1, SBPreviewDisabled = 2 };

typedef struct {
    mach_port_t inbox;
    uint64_t nonce;
    pid_t supervisor;
    pid_t sender;
    int sender_version;
} SBPreviewReceiver;

typedef struct {
    uint64_t kind, ticket;
} SBPreviewControl;

mach_port_t sb_preview_open_inbox(void);
void sb_preview_close_inbox(mach_port_t inbox);
int sb_preview_spawn(pid_t *pid, const char *path, const posix_spawn_file_actions_t *actions,
                     posix_spawnattr_t *attributes, char *const argv[], char *const envp[], mach_port_t inbox);
mach_port_t sb_preview_take_inbox(void);
void sb_preview_release_port(mach_port_t right);
int sb_preview_send(mach_port_t inbox, mach_port_t surface, uint64_t nonce, uint64_t ticket);
bool sb_preview_receive(SBPreviewReceiver *receiver, uint64_t ticket, mach_port_t *surface);
bool sb_preview_valid_surface(IOSurfaceRef surface, int width, int height, uint32_t pixel_format);
int sb_preview_socket_pair(int sockets[2]);
bool sb_preview_control_send(int fd, uint64_t kind, uint64_t ticket);
// 1 for a record, 0 for would-block, -1 for a closed or invalid stream.
int sb_preview_control_receive(int fd, SBPreviewControl *control);
