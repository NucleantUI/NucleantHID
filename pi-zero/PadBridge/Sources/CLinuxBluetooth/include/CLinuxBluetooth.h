//
//  CLinuxBluetooth.h
//  PadBridge
//
//  The few Linux Bluetooth pieces the bridge needs, without libbluetooth:
//  L2CAP sockets (sockaddr_l2), the mgmt control socket, and hidraw feature
//  reports. Addresses cross this header as 6 bytes in the order they are
//  written ("AA:BB:…" is {0xAA, 0xBB, …}); the kernel's reversed order stays
//  in the C file.
//

#ifndef CLINUXBLUETOOTH_H
#define CLINUXBLUETOOTH_H

#ifdef __linux__

#include <stddef.h>
#include <stdint.h>

/// A non-blocking L2CAP SEQPACKET socket listening on `psm` on every
/// adapter. Returns the descriptor, or -1 with errno set.
int clb_l2cap_listen(uint16_t psm);

/// Accept a connection on a listening L2CAP socket. The new socket is
/// non-blocking; `address` gets the remote device. -1 with errno set when
/// there is none (EAGAIN) or it failed.
int clb_l2cap_accept(int listener, uint8_t address[6]);

/// Start connecting a non-blocking L2CAP SEQPACKET socket to `psm` on the
/// device at `address`. Returns the descriptor — writable once connected,
/// see clb_socket_error — or -1 with errno set.
int clb_l2cap_connect(const uint8_t address[6], uint16_t psm);

/// The pending error of a socket (SO_ERROR): 0 once a connect succeeded.
int clb_socket_error(int fd);

/// A (blocking) Unix stream socket connected to `path`. -1 with errno set.
int clb_unix_connect(const char *path);

/// The mgmt control socket (HCI_CHANNEL_CONTROL). -1 with errno set.
int clb_mgmt_open(void);

/// Get (`set` = 0) or set (`set` = 1) a feature report on a hidraw device.
/// `buffer[0]` is the report number. Returns the length transferred, or -1
/// with errno set.
int clb_hidraw_feature(int fd, int set, uint8_t *buffer, size_t length);

/// The bus, vendor and product of a hidraw device. 0, or -1 with errno set.
int clb_hidraw_info(int fd, uint32_t *bus, uint16_t *vendor, uint16_t *product);

/// Block SIGINT, SIGTERM and SIGUSR1 and return a non-blocking signalfd
/// that reads them instead. -1 with errno set.
int clb_signal_fd(void);

/// The next signal waiting on a clb_signal_fd, or 0 when there is none.
int clb_read_signal(int fd);

/// Run `argv` (searched on PATH) and wait for it: its exit status, or -1.
int clb_run(char *const argv[]);

/// open(2) with a mode, which Swift can't pass to the variadic C function.
int clb_open(const char *path, int flags, unsigned int mode);

#endif

#endif
