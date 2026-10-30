# SPDX-License-Identifier: GPL-2.0-only
#
# @file ludlc.mk
#
# @brief Build settings shared by LuDLC and by out-of-tree modules that use it.
#
# @copyright
# Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
#
# @details
# Include it from a Kbuild file with LUDLC_SRC pointing at the LuDLC tree:
#
#	LUDLC_SRC ?= /path/to/ludlc
#	include $(LUDLC_SRC)/ludlc.mk
#	ccflags-y += $(LUDLC_CCFLAGS)
#
# The values below pick the width of ludlc_channel_t and ludlc_payload_size_t
# and the shape of struct ludlc_connection, so every module built against these
# headers has to be given the same ones. That is what this file is for: change
# a value here and both LuDLC and its users follow.

# A kernel configured with the LuDLC Kconfig, as one that carries the drivers
# in its tree, has the final word: an option its .config leaves unset is off,
# and no default here applies to it. Kconfig sets CONFIG_LUDLC_CORE whenever
# the drivers are on, and passes it to make through include/config/auto.conf,
# a file make includes; one given on the command line is an out-of-tree build
# choosing its modules. Include this file before assigning CONFIG_LUDLC_CORE.
ludlc-kconfig := $(if $(filter file,$(origin CONFIG_LUDLC_CORE)),y)

# Largest payload a packet may carry. Both ends of a link must agree on it too,
# so raise it only to match the peers.
CONFIG_LUDLC_MAX_PAYLOAD_SIZE ?= 32

CONFIG_LUDLC_PAYLOAD_BITS ?= 8
CONFIG_LUDLC_CHANNEL_BITS ?= 8

# A link here is worked on by whoever the kernel sends: the transport's receive
# path, the watchdog's work, a configfs write, a PM transition, and remove().
# The lock between them is a mutex, and a user callback has no business running
# under it, so the core must be the build that reports its confirmations after
# releasing it. Not a choice a command line gets to make, hence the override -
# and the core asks with #ifdef, so a 0 here would read as "yes" and only look
# like one.
override CONFIG_LUDLC_MT := 1

# The bus hosts a link per port, and each port names its own frame size, window,
# periods and channel tag from firmware or configfs. None of that can be a
# build-wide constant, so this port always reads the per-connection cfg: not a
# choice a command line gets to make, hence the override. For the same reason
# CONFIG_LUDLC_COMMON_CHAN_TAG is left out.
override CONFIG_LUDLC_MULTI_CONN := 1

# A build without checksums, for links whose transport checks the frames
# itself. The link arguments then have no checksum field, hence here. y or n.
CONFIG_LUDLC_NO_CSUM ?= n

ifneq ($(filter-out y n,$(CONFIG_LUDLC_NO_CSUM)),)
$(error CONFIG_LUDLC_NO_CSUM: y or n, not "$(CONFIG_LUDLC_NO_CSUM)")
endif

ludlc-ccflags-$(CONFIG_LUDLC_NO_CSUM) += -DCONFIG_LUDLC_NO_CSUM=1

# Framings compiled into the drivers, as the LUDLC_FRAMING_* Kconfig options
# pick them in tree. Out of tree all three by default, because a port takes
# its framing from firmware or configfs at runtime and the driver offers the
# list to userspace. Each is y or n; at least one has to stay. The serdev
# transport needs HDLC or COBS, the SPI transport RAW. They decide the shape
# of the framing state, hence here rather than in the Makefile.
ifneq ($(ludlc-kconfig),y)
CONFIG_LUDLC_FRAMING_HDLC ?= y
CONFIG_LUDLC_FRAMING_COBS ?= y
CONFIG_LUDLC_FRAMING_RAW  ?= y
endif

# Any other value, such as 1, would build a framing the headers do not
# declare. In tree, Kconfig leaves a framing that is off empty, which passes.
ifneq ($(filter-out y n,$(CONFIG_LUDLC_FRAMING_HDLC) \
		$(CONFIG_LUDLC_FRAMING_COBS) $(CONFIG_LUDLC_FRAMING_RAW)),)
$(error CONFIG_LUDLC_FRAMING_HDLC, _COBS and _RAW: y or n)
endif

ludlc-ccflags-$(CONFIG_LUDLC_FRAMING_HDLC) += -DCONFIG_LUDLC_FRAMING_HDLC=1
ludlc-ccflags-$(CONFIG_LUDLC_FRAMING_COBS) += -DCONFIG_LUDLC_FRAMING_COBS=1
ludlc-ccflags-$(CONFIG_LUDLC_FRAMING_RAW)  += -DCONFIG_LUDLC_FRAMING_RAW=1

# Framing objects preallocated per framing. None by default: which framings
# the ports end up running is not known until they are configured, so
# preallocating for all three would hold memory that mostly goes unused, and
# the kernel has a heap to take them from instead.
CONFIG_LUDLC_STATIC_FRAMING_NUM ?= 0

# The drivers take a framing by name, from firmware, module parameters and
# configfs, so the core keeps the lookup by name whatever the count.
LUDLC_FRAMING_BY_NAME := y

# The core's file list and the version, shared by every make-based build.
include $(LUDLC_SRC)/src/lib/ludlc-core.mk

LUDLC_CCFLAGS :=							\
	-I$(LUDLC_SRC)/src/include					\
	-I$(LUDLC_SRC)/src/lib/include					\
	-I$(LUDLC_SRC)/src/lib/platform/linux				\
	-DCONFIG_LUDLC_MT=$(CONFIG_LUDLC_MT)				\
	-DCONFIG_LUDLC_MULTI_CONN=$(CONFIG_LUDLC_MULTI_CONN)		\
	-DCONFIG_LUDLC_MAX_PAYLOAD_SIZE=$(CONFIG_LUDLC_MAX_PAYLOAD_SIZE) \
	-DCONFIG_LUDLC_PAYLOAD_BITS=$(CONFIG_LUDLC_PAYLOAD_BITS)	\
	-DCONFIG_LUDLC_CHANNEL_BITS=$(CONFIG_LUDLC_CHANNEL_BITS)	\
	$(ludlc-ccflags-y)						\
	-DCONFIG_LUDLC_STATIC_FRAMING_NUM=$(CONFIG_LUDLC_STATIC_FRAMING_NUM) \
	$(LUDLC_VERSION_CFLAGS)

# A kernel before 6.11 is built as gnu89 until 5.18, which rejects the
# declarations scoped_guard() puts in a for statement, and warns about a
# declaration after a statement, which guard() is. It also lacks helpers and
# headers the Linux port uses: src/lib/platform/linux/compat/ludlc_compat.h
# gives the helpers ahead of every source, and compat/linux/ the headers,
# after the kernel's own, so that a kernel which has one keeps its own. A user
# of these headers takes the flags too, as the headers rely on the helpers.
ludlc-linux-compat := $(LUDLC_SRC)/src/lib/platform/linux/compat
ludlc-before-6-11 := $(shell test $(VERSION) -lt 6 -o \
			     $(VERSION) -eq 6 -a $(PATCHLEVEL) -lt 11 && echo y)
ifeq ($(ludlc-before-6-11),y)
LUDLC_LINUX_COMPAT_CCFLAGS := -std=gnu11 -Wno-declaration-after-statement \
			      -I$(ludlc-linux-compat) \
			      -include $(ludlc-linux-compat)/ludlc_compat.h
endif
