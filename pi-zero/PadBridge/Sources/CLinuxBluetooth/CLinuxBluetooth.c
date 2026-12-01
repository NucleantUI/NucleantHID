//
//  CLinuxBluetooth.c
//  PadBridge
//

// accept4, SOCK_NONBLOCK
#define _GNU_SOURCE

#include "CLinuxBluetooth.h"

#ifdef __linux__

#include <endian.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#define CLB_AF_BLUETOOTH 31
#define CLB_BTPROTO_L2CAP 0
#define CLB_BTPROTO_HCI 1
#define CLB_HCI_DEV_NONE 0xffff
#define CLB_HCI_CHANNEL_CONTROL 3

/// bdaddr_t: least significant byte first.
typedef struct {
    uint8_t b[6];
} __attribute__((packed)) clb_bdaddr;

/// The kernel's struct sockaddr_l2.
struct clb_sockaddr_l2 {
    sa_family_t l2_family;
    uint16_t l2_psm;
    clb_bdaddr l2_bdaddr;
    uint16_t l2_cid;
    uint8_t l2_bdaddr_type;
};

/// The kernel's struct sockaddr_hci.
struct clb_sockaddr_hci {
    sa_family_t hci_family;
    uint16_t hci_dev;
    uint16_t hci_channel;
};

struct clb_hidraw_devinfo {
    uint32_t bustype;
    int16_t vendor;
    int16_t product;
};

#define CLB_IOC(dir, type, nr, size) \
    (((unsigned long)(dir) << 30) | ((unsigned long)(size) << 16) | ((unsigned long)(type) << 8) | (unsigned long)(nr))
#define CLB_IOC_WRITE 1UL
#define CLB_IOC_READ 2UL
#define CLB_HIDIOCGRAWINFO CLB_IOC(CLB_IOC_READ, 'H', 0x03, sizeof(struct clb_hidraw_devinfo))
#define CLB_HIDIOCSFEATURE(len) CLB_IOC(CLB_IOC_WRITE | CLB_IOC_READ, 'H', 0x06, len)
#define CLB_HIDIOCGFEATURE(len) CLB_IOC(CLB_IOC_WRITE | CLB_IOC_READ, 'H', 0x07, len)

static void clb_fill_l2(struct clb_sockaddr_l2 *sa, const uint8_t address[6], uint16_t psm) {
    memset(sa, 0, sizeof(*sa));
    sa->l2_family = CLB_AF_BLUETOOTH;
    sa->l2_psm = htole16(psm);
    if (address) {
        for (int i = 0; i < 6; i++) {
            sa->l2_bdaddr.b[i] = address[5 - i];
        }
    }
}

static int clb_l2cap_socket(void) {
    return socket(CLB_AF_BLUETOOTH, SOCK_SEQPACKET | SOCK_NONBLOCK | SOCK_CLOEXEC, CLB_BTPROTO_L2CAP);
}

int clb_l2cap_listen(uint16_t psm) {
    int fd = clb_l2cap_socket();
    if (fd < 0) {
        return -1;
    }
    struct clb_sockaddr_l2 sa;
    clb_fill_l2(&sa, NULL, psm);
    if (bind(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0 || listen(fd, 2) < 0) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
}

int clb_l2cap_accept(int listener, uint8_t address[6]) {
    struct clb_sockaddr_l2 sa;
    socklen_t length = sizeof(sa);
    memset(&sa, 0, sizeof(sa));
    int fd = accept4(listener, (struct sockaddr *)&sa, &length, SOCK_NONBLOCK | SOCK_CLOEXEC);
    if (fd < 0) {
        return -1;
    }
    for (int i = 0; i < 6; i++) {
        address[i] = sa.l2_bdaddr.b[5 - i];
    }
    return fd;
}

int clb_l2cap_connect(const uint8_t address[6], uint16_t psm) {
    int fd = clb_l2cap_socket();
    if (fd < 0) {
        return -1;
    }
    struct clb_sockaddr_l2 sa;
    clb_fill_l2(&sa, address, psm);
    if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0 && errno != EINPROGRESS && errno != EAGAIN) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
}

int clb_socket_error(int fd) {
    int error = 0;
    socklen_t length = sizeof(error);
    if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) < 0) {
        return errno;
    }
    return error;
}

int clb_unix_connect(const char *path) {
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) {
        return -1;
    }
    struct sockaddr_un sa;
    memset(&sa, 0, sizeof(sa));
    sa.sun_family = AF_UNIX;
    strncpy(sa.sun_path, path, sizeof(sa.sun_path) - 1);
    if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
}

int clb_mgmt_open(void) {
    int fd = socket(CLB_AF_BLUETOOTH, SOCK_RAW | SOCK_CLOEXEC, CLB_BTPROTO_HCI);
    if (fd < 0) {
        return -1;
    }
    struct clb_sockaddr_hci sa;
    memset(&sa, 0, sizeof(sa));
    sa.hci_family = CLB_AF_BLUETOOTH;
    sa.hci_dev = CLB_HCI_DEV_NONE;
    sa.hci_channel = CLB_HCI_CHANNEL_CONTROL;
    if (bind(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
        int saved = errno;
        close(fd);
        errno = saved;
        return -1;
    }
    return fd;
}

int clb_hidraw_feature(int fd, int set, uint8_t *buffer, size_t length) {
    unsigned long request = set ? CLB_HIDIOCSFEATURE(length) : CLB_HIDIOCGFEATURE(length);
    return ioctl(fd, request, buffer);
}

int clb_signal_fd(void) {
    sigset_t mask;
    sigemptyset(&mask);
    sigaddset(&mask, SIGINT);
    sigaddset(&mask, SIGTERM);
    sigaddset(&mask, SIGUSR1);
    if (sigprocmask(SIG_BLOCK, &mask, NULL) < 0) {
        return -1;
    }
    return signalfd(-1, &mask, SFD_NONBLOCK | SFD_CLOEXEC);
}

int clb_read_signal(int fd) {
    struct signalfd_siginfo info;
    ssize_t length = read(fd, &info, sizeof(info));
    if (length != (ssize_t)sizeof(info)) {
        return 0;
    }
    return (int)info.ssi_signo;
}

int clb_run(char *const argv[]) {
    pid_t pid;
    if (posix_spawnp(&pid, argv[0], NULL, NULL, argv, environ) != 0) {
        return -1;
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            return -1;
        }
    }
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int clb_open(const char *path, int flags, unsigned int mode) {
    return open(path, flags | O_CLOEXEC, (mode_t)mode);
}

int clb_hidraw_info(int fd, uint32_t *bus, uint16_t *vendor, uint16_t *product) {
    struct clb_hidraw_devinfo info;
    memset(&info, 0, sizeof(info));
    if (ioctl(fd, CLB_HIDIOCGRAWINFO, &info) < 0) {
        return -1;
    }
    *bus = info.bustype;
    *vendor = (uint16_t)info.vendor;
    *product = (uint16_t)info.product;
    return 0;
}

#endif
