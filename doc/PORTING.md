<!-- SPDX-License-Identifier: (Apache-2.0 OR GPL-2.0-only) -->
<!-- Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors -->

# Porting LuDLC

A port is a directory. The ones in this tree get no special treatment from
the build system, and a port kept outside this tree is built the same way.
Nothing below depends on where the directory is.

## What a port provides

Three headers, included by those names from the core:

| Header | Provides |
| --- | --- |
| `ludlc_platform.h` | Types, locks, atomics, timers; the inline hooks |
| `ludlc_platform_args.h` | The per-transport argument union |
| `ludlc_logger.h` | `LUDLC_LOG_*` |

`src/lib/include/ludlc_platform_api.h` declares the functions the core calls
and documents which of them a port may supply as an inline instead, by
defining the matching `LUDLC_PLATFORM_*_INLINED` macro. That header defines the
API; this file covers only the build.

A port also provides its own sources: the platform implementation and its
transports.

## A CMake port

Add a `CMakeLists.txt` that sets `PLATFORM_SRC` to the sources and adds the
port's own directory to the include path:

```cmake
target_include_directories(ludlc_includes INTERFACE
	"${CMAKE_CURRENT_SOURCE_DIR}"
)

set(PLATFORM_SRC
	${CMAKE_CURRENT_SOURCE_DIR}/my_platform.c
	${CMAKE_CURRENT_SOURCE_DIR}/my_serial.c
	CACHE INTERNAL "my port sources"
)
```

`PLATFORM_DEFS`, if set, is added to the compile definitions. Everything else,
such as `find_package`, generated headers and link libraries, is up to the
port.

Build against it by naming the directory:

```sh
cmake -B build -DLUDLC_PLATFORM_DIR=/path/to/my_port
```

`TARGET_PLATFORM` then defaults to the directory's name, and
`TARGET_PLATFORM_<NAME>` is set in upper case so that a port can test for
itself. Pass `-DTARGET_PLATFORM=` as well to use a different name.

## A make port

Name the configuration and the platform sources, all below the port's
directory, in the port's own `ludlc-port.mk`, beside the port headers.
`ludlc.mk` is LuDLC's own file and is not used for this:

```make
CONFIG_LUDLC_FRAMING_HDLC := y
CONFIG_LUDLC_FRAMING_COBS := n
CONFIG_LUDLC_FRAMING_RAW  := n

LUDLC_PORT_SRCS := \
	$(LUDLC_PORT_DIR)/my_platform.c \
	$(LUDLC_PORT_DIR)/my_serial.c

LUDLC_CONFIG := \
	-DCONFIG_LUDLC_MULTI_CONN=0 \
	-DCONFIG_LUDLC_FRAMING_HDLC=1
```

The parent names the checkout and the port, then includes LuDLC's make
infrastructure:

```make
LUDLC_DIR := ../../ludlc
LUDLC_PORT_DIR := $(CURDIR)/ludlc_port

include $(LUDLC_DIR)/src/lib/ludlc-port.mk

OBJS += $(LUDLC_OBJS)
```

The include builds the core and the port into `LUDLC_OBJS`, below
`LUDLC_BUILD_DIR`. That directory defaults to `$(O)/ludlc`, or `./ludlc`
without `O`; set it before the include if the parent uses another output
convention. It uses the parent's `CC` and `CFLAGS`, appends the three include
paths, the version definition and `LUDLC_CONFIG`, and writes a dependency
file beside each object, which the parent includes with its own. A port may
set `LUDLC_CORE_CFLAGS` for flags that apply only to the core.

`LUDLC_SRCS` lists the sources of both, the core's and the port's.
`LUDLC_VERSION_STRING` is the version of the checkout, suffix included, and
`LUDLC_VERSION_CFLAGS` passes it to the code as a definition of the same name,
for a port that needs to print it.

Set the framings in the port's `ludlc-port.mk`. The infrastructure reads it
before it selects the core sources. A codec has no `#ifdef` on its own config,
so a framing is left out of the image by dropping its file from `LUDLC_SRCS`.
Pass the same values to the compiler as `-DCONFIG_LUDLC_FRAMING_*`, which is
what the headers read. At least one framing must be on.

A port lists only its own sources. `src/lib/ludlc-port.mk` takes the core
sources from `ludlc-core.mk`, which keeps the port building when the core
gains or loses a file.

## Configuration

A port configures the build with `-DCONFIG_LUDLC_*`. The defaults, and the
type widths they select, are in `ludlc_proto.h` and `ludlc_framing.h`. Both
ends of a link must agree on the payload ceiling, the window and the framing,
so those cannot be chosen freely.

A port whose build runs one checksum can have the escaping framing compute it
inline. It sets `-DCONFIG_LUDLC_SINGLE_CSUM=1`, and its `ludlc_platform.h`
provides `LUDLC_PLATFORM_CSUM_OCTETS` and three hooks for each direction,
`ludlc_platform_csum_tx_init()`, `_tx()` and `_tx_final()` for transmit and
`ludlc_platform_csum_rx_init()`, `_rx()` and `_rx_ok()` for receive. The
`_tx()` and `_rx()` hooks take a run of octets, a pointer and a length, which
is what a CRC unit wants fed. Each direction may use its own backend, a CRC
unit on one side and software on the other. `ludlc_private.h` describes the
contract. The Zephyr port offers this as `CONFIG_LUDLC_SINGLE_CSUM`, where the
application defines the hooks inline in `ludlc_app_csum.h`, for the checksum
the configuration chooses.

The tag in the channel field is fixed the same way. A port with one
connection runs `CONFIG_LUDLC_CHAN_TAG_BITS` on its link, zero and so no tag
by default, and a port with several can have every link run it by setting
`-DCONFIG_LUDLC_COMMON_CHAN_TAG=1`. The width is then a constant the core
folds into its masks, and `struct ludlc_conn_cfg` has no `chan_tag_bits`.
Otherwise each link sets its own there. Both ends of a link must agree on
it.

A port whose links all run over a transport that checks its own frames, such
as CAN or an SPI controller with a CRC unit, can leave the checksum out
altogether with `-DCONFIG_LUDLC_NO_CSUM=1`. The framings then compile no
checksum code, a frame buffer has no room for one, and `struct ludlc_csum` is
only declared, so the port's link arguments have no checksum field either. It
cannot be combined with `CONFIG_LUDLC_SINGLE_CSUM`.
