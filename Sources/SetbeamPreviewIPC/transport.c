// MIT, like the rest of Setbeam.
#include "SetbeamPreviewIPC.h"

#include <bsm/libbsm.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <sys/socket.h>
#include <unistd.h>

enum { SurfaceMessageID = 0x53425046 };

typedef struct {
    mach_msg_header_t header;
    mach_msg_body_t body;
    mach_msg_port_descriptor_t surface;
    uint64_t nonce, ticket;
} SurfaceMessage;

mach_port_t sb_preview_open_inbox(void) {
    mach_port_t inbox = MACH_PORT_NULL;
    mach_port_options_t options = {
        .flags = MPO_QLIMIT | MPO_INSERT_SEND_RIGHT,
        .mpl = {.mpl_qlimit = SBPreviewSurfaceLimit}
    };
    if (mach_port_construct(mach_task_self(), &options, 0, &inbox) != KERN_SUCCESS)
        return MACH_PORT_NULL;
    return inbox;
}

void sb_preview_close_inbox(mach_port_t inbox) {
    if (MACH_PORT_VALID(inbox)) mach_port_destruct(mach_task_self(), inbox, -1, 0);
}

void sb_preview_release_port(mach_port_t right) {
    if (MACH_PORT_VALID(right)) mach_port_deallocate(mach_task_self(), right);
}

static void release_registrations(mach_port_array_t ports, mach_msg_type_number_t count) {
    for (unsigned i = 0; i < count; i++) sb_preview_release_port(ports[i]);
    vm_deallocate(mach_task_self(), (vm_address_t)ports, count * sizeof(*ports));
}

int sb_preview_spawn(pid_t *pid, const char *path, const posix_spawn_file_actions_t *actions,
                     posix_spawnattr_t *attributes, char *const argv[], char *const envp[], mach_port_t inbox) {
    // XNU's per-spawn registration API is SPI. An unavailable or occupied slot
    // leaves all task registrations alone and the caller retries with raw video.
    typedef int (*SetPorts)(posix_spawnattr_t *, mach_port_t *, uint32_t);
    SetPorts set_ports = (SetPorts)dlsym(RTLD_DEFAULT, "posix_spawnattr_set_registered_ports_np");
    if (!set_ports) return ENOTSUP;
    mach_port_array_t ports = NULL;
    mach_msg_type_number_t count = 0;
    if (mach_ports_lookup(mach_task_self(), &ports, &count) != KERN_SUCCESS) return EIO;
    int error = EBUSY;
    if (count > SBPreviewRegistrationSlot && ports[SBPreviewRegistrationSlot] == MACH_PORT_NULL) {
        ports[SBPreviewRegistrationSlot] = inbox;
        error = set_ports(attributes, ports, count);
        if (!error) error = posix_spawn(pid, path, actions, attributes, argv, envp);
        ports[SBPreviewRegistrationSlot] = MACH_PORT_NULL;
    }
    // The spawn attributes store names, so keep the snapshot rights through spawn.
    release_registrations(ports, count);
    return error;
}

mach_port_t sb_preview_take_inbox(void) {
    mach_port_array_t ports = NULL;
    mach_msg_type_number_t count = 0;
    if (mach_ports_lookup(mach_task_self(), &ports, &count) != KERN_SUCCESS) return MACH_PORT_NULL;
    mach_port_t inbox = MACH_PORT_NULL;
    if (count > SBPreviewRegistrationSlot && MACH_PORT_VALID(ports[SBPreviewRegistrationSlot])) {
        inbox = ports[SBPreviewRegistrationSlot];
        ports[SBPreviewRegistrationSlot] = MACH_PORT_NULL;
        // Do not pass this send right to VideoToolbox or any later descendants.
        if (mach_ports_register(mach_task_self(), ports, count) != KERN_SUCCESS) {
            sb_preview_release_port(inbox);
            inbox = MACH_PORT_NULL;
        }
    }
    release_registrations(ports, count);
    return inbox;
}

int sb_preview_send(mach_port_t inbox, mach_port_t surface, uint64_t nonce, uint64_t ticket) {
    SurfaceMessage message = {
        .header = {
            .msgh_bits = MACH_MSGH_BITS_COMPLEX | MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, 0),
            .msgh_size = sizeof(message), .msgh_remote_port = inbox, .msgh_id = SurfaceMessageID
        },
        .body = {.msgh_descriptor_count = 1},
        .surface = {.name = surface, .disposition = MACH_MSG_TYPE_COPY_SEND, .type = MACH_MSG_PORT_DESCRIPTOR},
        .nonce = nonce, .ticket = ticket
    };
    return mach_msg(&message.header, MACH_SEND_MSG | MACH_SEND_TIMEOUT,
                    sizeof(message), 0, MACH_PORT_NULL, 0, MACH_PORT_NULL);
}

static bool owns_sender(SBPreviewReceiver *receiver, audit_token_t token) {
    pid_t pid = audit_token_to_pid(token);
    int version = audit_token_to_pidversion(token);
    if (pid <= 0 || receiver->supervisor <= 0) return false;
    if (receiver->sender) return receiver->sender == pid && receiver->sender_version == version;
    // The owned supervisor spawns exactly one child in its process group.
    struct proc_bsdinfo sender = {0};
    if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &sender, sizeof(sender)) != sizeof(sender) ||
        sender.pbi_ppid != (uint32_t)receiver->supervisor ||
        sender.pbi_pgid != (uint32_t)receiver->supervisor) return false;
    receiver->sender = pid;
    receiver->sender_version = version;
    return true;
}

bool sb_preview_receive(SBPreviewReceiver *receiver, uint64_t ticket, mach_port_t *surface) {
    struct {
        SurfaceMessage message;
        mach_msg_audit_trailer_t trailer;
    } incoming = {0};
    *surface = MACH_PORT_NULL;
    // The sender commits the descriptor before publishing its stdout marker.
    mach_msg_option_t options = MACH_RCV_MSG | MACH_RCV_TIMEOUT |
        MACH_RCV_TRAILER_TYPE(MACH_MSG_TRAILER_FORMAT_0) | MACH_RCV_TRAILER_ELEMENTS(MACH_RCV_TRAILER_AUDIT);
    if (mach_msg(&incoming.message.header, options, 0, sizeof(incoming), receiver->inbox, 0, MACH_PORT_NULL) != KERN_SUCCESS)
        return false;
    SurfaceMessage *message = &incoming.message;
    bool valid = message->header.msgh_size == sizeof(*message) && message->header.msgh_id == SurfaceMessageID &&
        (message->header.msgh_bits & MACH_MSGH_BITS_COMPLEX) && message->body.msgh_descriptor_count == 1 &&
        message->surface.type == MACH_MSG_PORT_DESCRIPTOR && message->surface.disposition == MACH_MSG_TYPE_PORT_SEND &&
        MACH_PORT_VALID(message->surface.name) && incoming.trailer.msgh_trailer_size >= sizeof(incoming.trailer) &&
        message->nonce == receiver->nonce && message->ticket == ticket &&
        owns_sender(receiver, incoming.trailer.msgh_audit);
    if (valid) *surface = message->surface.name;
    else mach_msg_destroy(&message->header);
    return valid;
}

bool sb_preview_valid_surface(IOSurfaceRef surface, int width, int height, uint32_t pixel_format) {
    if (!surface || width < 2 || height < 2 || width > 3840 || height > 2160 || (width & 1) || (height & 1) ||
        IOSurfaceGetWidth(surface) != (size_t)width || IOSurfaceGetHeight(surface) != (size_t)height ||
        IOSurfaceGetPixelFormat(surface) != pixel_format || IOSurfaceGetPlaneCount(surface) != 2) return false;
    size_t bytes = IOSurfaceGetAllocSize(surface);
    if (bytes < (size_t)width * height * 3 / 2 || bytes > 16 * 1024 * 1024) return false;
    uintptr_t base = (uintptr_t)IOSurfaceGetBaseAddress(surface);
    size_t previous_end = 0;
    for (size_t plane = 0; plane < 2; plane++) {
        size_t elements = (size_t)width >> plane, rows = (size_t)height >> plane;
        size_t stride = IOSurfaceGetBytesPerRowOfPlane(surface, plane);
        uintptr_t start = (uintptr_t)IOSurfaceGetBaseAddressOfPlane(surface, plane);
        if (!base || start < base || IOSurfaceGetWidthOfPlane(surface, plane) != elements ||
            IOSurfaceGetHeightOfPlane(surface, plane) != rows ||
            IOSurfaceGetBytesPerElementOfPlane(surface, plane) != 1u << plane ||
            stride < (size_t)width || stride > (size_t)width + 512) return false;
        size_t offset = start - base, span = (rows - 1) * stride + (size_t)width;
        if (offset < previous_end || offset > bytes || span > bytes - offset) return false;
        previous_end = offset + span;
    }
    return true;
}

int sb_preview_socket_pair(int sockets[2]) {
    if (socketpair(AF_UNIX, SOCK_DGRAM, 0, sockets) < 0) return errno;
    const int no_sigpipe = 1;
    for (int i = 0; i < 2; i++) {
        if (fcntl(sockets[i], F_SETFD, FD_CLOEXEC) < 0 || fcntl(sockets[i], F_SETFL, O_NONBLOCK) < 0 ||
            setsockopt(sockets[i], SOL_SOCKET, SO_NOSIGPIPE, &no_sigpipe, sizeof(no_sigpipe)) < 0) {
            int error = errno;
            close(sockets[0]);
            close(sockets[1]);
            return error;
        }
    }
    return 0;
}

bool sb_preview_control_send(int fd, uint64_t kind, uint64_t ticket) {
    SBPreviewControl control = {kind, ticket};
    ssize_t sent;
    do { sent = send(fd, &control, sizeof(control), 0); } while (sent < 0 && errno == EINTR);
    return sent == sizeof(control);
}

int sb_preview_control_receive(int fd, SBPreviewControl *control) {
    ssize_t received;
    // An extra byte distinguishes oversize datagrams from valid records.
    unsigned char bytes[sizeof(*control) + 1];
    do { received = recv(fd, bytes, sizeof(bytes), 0); } while (received < 0 && errno == EINTR);
    if (received < 0 && errno == EAGAIN) return 0;
    if (received != sizeof(*control)) return -1;
    __builtin_memcpy(control, bytes, sizeof(*control));
    return 1;
}
