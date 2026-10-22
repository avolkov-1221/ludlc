# SPDX-License-Identifier: GPL-2.0-only
#
# @file Makefile
#
# @brief Kbuild fragment for the LuDLC Linux drivers.
#
# @copyright
# Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
#
# @details
# The top-level Makefile descends here via `obj-m += src/lib/platform/linux/`,
# so module composition and the per-directory build flags live in this file.

# Header search paths and the defines a user of these headers must match,
# shared with those users through ludlc.mk. Included first: ludlc.mk tells a
# kernel configured with LuDLC by CONFIG_LUDLC_CORE, which is assigned below.
# $(KBUILD_EXTMOD) is the external-module root (the make M= directory).
LUDLC_SRC := $(KBUILD_EXTMOD)
include $(LUDLC_SRC)/ludlc.mk

ccflags-y += $(LUDLC_CCFLAGS)
ccflags-y += $(LUDLC_LINUX_COMPAT_CCFLAGS)

# A kernel configured with LuDLC has the LuDLC Kconfig symbols in its .config,
# and the final word on them (see ludlc.mk). Against any other kernel, which
# only an out-of-tree (make M=) build meets, they are defined here. Flip a
# value to n to drop the corresponding module from the build.
ifneq ($(ludlc-kconfig),y)

# A transport needs the bus it speaks, which our Kconfig says with `depends on`
# and nothing reads out of tree. Worse, the argument union in
# ludlc_platform_args.h has an arm per bus behind the same condition, so
# building a transport for a bus the target kernel left out does not fail on
# the missing bus but on a struct member that is not there - which says nothing
# about what is wrong. Default each transport to what the kernel can carry, and
# let a value given on the command line override it.
CONFIG_LUDLC_CORE       ?= m
CONFIG_LUDLC_SERDEV     ?= $(if $(CONFIG_SERIAL_DEV_BUS),m,n)
CONFIG_LUDLC_SPI_MASTER ?= $(if $(CONFIG_SPI_MASTER),m,n)

# The configfs front-end of the core and of every transport. On by default
# wherever the target kernel has configfs; set it to n to take links from
# firmware and module parameters only, configfs or not. A bool: y or n.
CONFIG_LUDLC_CONFIG_FS  ?= $(if $(CONFIG_CONFIGFS_FS),y,n)

ifeq ($(filter y n,$(CONFIG_LUDLC_CONFIG_FS)),)
$(error CONFIG_LUDLC_CONFIG_FS: y or n, not \
	"$(CONFIG_LUDLC_CONFIG_FS)")
endif

ccflags-$(CONFIG_LUDLC_CONFIG_FS) += -DCONFIG_LUDLC_CONFIG_FS=1

# The checksums, unless ludlc.mk builds without them.
ifneq ($(CONFIG_LUDLC_NO_CSUM),y)

# The checksums built into the core, for firmware, configfs or the crc=
# parameter to name:
#
#   CCITT_PR0   crc16-ccitt-pr0   CRC-16/KERMIT
#   X25_PR1     crc16-x25-pr1     HDLC FCS-16, as X.25 and PPP send it
#   CRC16_PR0   crc16-pr0         CRC-16/ARC
#   CRC32_PR0   crc32-ccitt-pr0   CRC-32, zero seed
#
# Each is on where the target kernel has the CRC library it is computed with,
# which is checked for below. A bool: y or n. Set all but one to n for a core
# running a single checksum.
ludlc-crcs := CCITT_PR0 X25_PR1 CRC16_PR0 CRC32_PR0

ludlc-crc-lib-CCITT_PR0 := CRC_CCITT
ludlc-crc-lib-X25_PR1   := CRC_CCITT
ludlc-crc-lib-CRC16_PR0 := CRC16
ludlc-crc-lib-CRC32_PR0 := CRC32

ludlc-crc-name-CCITT_PR0 := crc16-ccitt-pr0
ludlc-crc-name-X25_PR1   := crc16-x25-pr1
ludlc-crc-name-CRC16_PR0 := crc16-pr0
ludlc-crc-name-CRC32_PR0 := crc32-ccitt-pr0

CONFIG_LUDLC_CRC_CCITT_PR0 ?= $(if $(CONFIG_CRC_CCITT),y,n)
CONFIG_LUDLC_CRC_X25_PR1   ?= $(if $(CONFIG_CRC_CCITT),y,n)
CONFIG_LUDLC_CRC_CRC16_PR0 ?= $(if $(CONFIG_CRC16),y,n)
CONFIG_LUDLC_CRC_CRC32_PR0 ?= $(if $(CONFIG_CRC32),y,n)

$(foreach c,$(ludlc-crcs),$(if $(filter y n,$(CONFIG_LUDLC_CRC_$(c))),,\
	$(error CONFIG_LUDLC_CRC_$(c): y or n, not "$(CONFIG_LUDLC_CRC_$(c))")))

ludlc-crcs-on := $(foreach c,$(ludlc-crcs),\
	$(if $(filter y,$(CONFIG_LUDLC_CRC_$(c))),$(c)))
ludlc-crc-names := none $(foreach c,$(ludlc-crcs-on),$(ludlc-crc-name-$(c)))

# The checksum a link runs when neither the crc= module parameter, firmware nor
# configfs names one: "none" or the name of a checksum built above, by default
# the first one built. Both ends of a link must agree on it, so change it only
# to match the peers. The core would not load with any other name, so stop
# rather than let it through.
CONFIG_LUDLC_CRC_DFLT ?= $(or $(word 2,$(ludlc-crc-names)),none)

ifeq ($(filter $(CONFIG_LUDLC_CRC_DFLT),$(ludlc-crc-names)),)
$(error CONFIG_LUDLC_CRC_DFLT: "$(CONFIG_LUDLC_CRC_DFLT)" is not one of: \
	$(ludlc-crc-names))
endif

ccflags-y += -DCONFIG_LUDLC_CRC_DFLT=\"$(CONFIG_LUDLC_CRC_DFLT)\"
ccflags-y += $(foreach c,$(ludlc-crcs-on),-DCONFIG_LUDLC_CRC_$(c)=1)

endif

endif # !ludlc-kconfig

# The driver_override of the driver core, generic since 7.0 and in 6.12.80 and
# 6.6.142 among the stable kernels, is optional for this bus: offer it where
# the kernel has it.
ifneq ($(shell grep -qs device_match_driver_override \
		$(srctree)/include/linux/device.h && echo y),)
ccflags-y += -DLUDLC_HAVE_DRIVER_OVERRIDE
endif

ccflags-y += $(LUDLC_LINUX_COMPAT_CCFLAGS)

# The driver_override of the driver core, generic since 7.0 and in 6.12.80 and
# 6.6.142 among the stable kernels, is optional for this bus: offer it where
# the kernel has it.
ifneq ($(shell grep -qs device_match_driver_override \
		$(srctree)/include/linux/device.h && echo y),)
ccflags-y += -DLUDLC_HAVE_DRIVER_OVERRIDE
endif

# Core module: protocol core + software bus and module entry point
# (ludlc_bus.o, the replacement of other platforms ludlc_platform.c) + the
# checksums a link can run (ludlc_csum.o), which belong to the link rather
# than to whatever carries it and are therefore shared by every transport. A
# build without checksums has no ludlc_csum.o.
#
# The core objects are derived from ludlc-core.mk, which every build system in
# the tree reads, so that this list does not have to track the core's files.
# Kbuild needs them relative to this directory, two levels below src/lib.
include $(LUDLC_SRC)/src/lib/ludlc-core.mk

ludlc_core-y := $(addprefix ../../,$(LUDLC_CORE_NAMES:.c=.o))	\
		ludlc_bus.o

ifneq ($(CONFIG_LUDLC_NO_CSUM),y)
ludlc_core-y += ludlc_csum.o
endif

# configfs front-end, with CONFIG_LUDLC_CONFIG_FS. The bus device nodes
# (ludlc_cfg.o) and the port directory every transport shares
# (ludlc_cfg_port.o) belong to the link rather than to whatever carries it.
ludlc_core-$(CONFIG_LUDLC_CONFIG_FS) += ludlc_cfg.o ludlc_cfg_port.o

obj-$(CONFIG_LUDLC_CORE) += ludlc_core.o

# What each module needs from the target kernel. A target that only deletes
# files is run without the kernel's .config, which would leave every CONFIG_
# above empty and every check below wrong, so ask only when something is
# actually being compiled. CONFIG_MODULES is set either way in that case, since
# these are modules. `filter m y` rather than "not n" for the same reason: a
# module that is not being built has nothing to require.
ifneq ($(CONFIG_MODULES),)

# No transport needs a CRC library of its own, but each checksum built in
# needs the one it is computed with. Our `select` lines are inert out of tree -
# nothing here parses the LuDLC Kconfig, so ask the target kernel plainly,
# rather than leave an undefined CRC table to modpost.
ifneq ($(filter m y,$(CONFIG_LUDLC_CORE)),)
$(foreach c,$(ludlc-crcs-on),$(if $(CONFIG_$(ludlc-crc-lib-$(c))),,\
	$(error LuDLC CONFIG_LUDLC_CRC_$(c) needs \
		CONFIG_$(ludlc-crc-lib-$(c)) (y or m) in the target kernel)))
endif

# The defaults above already leave out a transport whose bus the kernel does
# not have. Getting here means one was asked for on the command line anyway,
# and the compiler's account of that is a missing struct member, so say it
# here instead.
ifneq ($(filter m y,$(CONFIG_LUDLC_SERDEV)),)
ifeq ($(CONFIG_SERIAL_DEV_BUS),)
$(error LuDLC serdev transport needs \
	CONFIG_SERIAL_DEV_BUS (y or m) in the target kernel)
endif
endif

ifneq ($(filter m y,$(CONFIG_LUDLC_SPI_MASTER)),)
ifeq ($(CONFIG_SPI_MASTER),)
$(error LuDLC SPI transport needs \
	CONFIG_SPI_MASTER (y or m) in the target kernel)
endif
endif

# A transport also needs a framing it can carry, which our Kconfig says with
# `depends on` and `select`: the serdev one a framing that delimits itself, the
# SPI one the raw frame it falls back on. Left to the compiler, the second
# shows up as an undeclared ludlc_framing_raw.
ifneq ($(filter m y,$(CONFIG_LUDLC_SERDEV)),)
ifeq ($(filter y,\
	$(CONFIG_LUDLC_FRAMING_HDLC) $(CONFIG_LUDLC_FRAMING_COBS)),)
$(error LuDLC serdev transport needs CONFIG_LUDLC_FRAMING_HDLC or \
	CONFIG_LUDLC_FRAMING_COBS; CONFIG_LUDLC_SERDEV=n builds without it)
endif
endif

ifneq ($(filter m y,$(CONFIG_LUDLC_SPI_MASTER)),)
ifeq ($(filter y,$(CONFIG_LUDLC_FRAMING_RAW)),)
$(error LuDLC SPI transport needs CONFIG_LUDLC_FRAMING_RAW; \
	CONFIG_LUDLC_SPI_MASTER=n builds without it)
endif
endif

ifeq ($(CONFIG_LUDLC_CONFIG_FS),y)
ifeq ($(CONFIG_CONFIGFS_FS),)
$(error LuDLC configfs front-end needs \
	CONFIG_CONFIGFS_FS (y or m) in the target kernel)
endif
endif

endif

# Serial transport: the serdev driver (ludlc_serdev_drv.o) plus its optional
# configfs front-end.
ludlc_serdev-y := ludlc_serdev_drv.o
ludlc_serdev-$(CONFIG_LUDLC_CONFIG_FS) += ludlc_serdev_cfg.o

obj-$(CONFIG_LUDLC_SERDEV) += ludlc_serdev.o

# SPI transport: a link to a peer on a bus this system drives, plus its
# optional configfs front-end.
ludlc_spi_master-y := ludlc_spi_master_drv.o
ludlc_spi_master-$(CONFIG_LUDLC_CONFIG_FS) += ludlc_spi_cfg.o

obj-$(CONFIG_LUDLC_SPI_MASTER) += ludlc_spi_master.o
