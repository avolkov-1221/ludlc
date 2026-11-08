# SPDX-License-Identifier: (Apache-2.0 OR GPL-2.0-only)
#
# @file ludlc-port.mk
#
# @brief Build LuDLC and a make-based port as objects for its parent.
#
# @copyright
# Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
#
# @details
# Works the same for a port in platform/ and for one outside this tree. The
# port names its sources and configuration; this file selects the core
# sources, supplies the include paths and version, and builds both into an
# object directory belonging to the parent.
#
# Include it from the parent with LUDLC_DIR pointing at the LuDLC checkout and
# LUDLC_PORT_DIR at the port's directory, which holds the platform headers and
# a ludlc-port.mk of its own. O, CC and CFLAGS have their usual make meanings:
#
#	LUDLC_DIR := ../../ludlc
#	LUDLC_PORT_DIR := $(CURDIR)/ludlc_port
#	include $(LUDLC_DIR)/src/lib/ludlc-port.mk
#
#	OBJS += $(LUDLC_OBJS)
#
# The port's ludlc-port.mk names LUDLC_PORT_SRCS and LUDLC_CONFIG, and may set
# LUDLC_CORE_CFLAGS, which only the core is compiled with. LUDLC_BUILD_DIR
# defaults to $(O)/ludlc, or ./ludlc without O. The compiler writes a
# dependency file beside each object, for the parent to include with its
# own. See doc/PORTING.md for the complete contract.

ifeq ($(LUDLC_DIR),)
$(error LUDLC_DIR is unset: point it at the LuDLC checkout)
endif

LUDLC_LIB_DIR := $(LUDLC_DIR)/src/lib

ifeq ($(wildcard $(LUDLC_LIB_DIR)/ludlc.c),)
$(error LUDLC_DIR ($(LUDLC_DIR)) is not a LuDLC checkout)
endif

ifeq ($(LUDLC_PORT_DIR),)
$(error LUDLC_PORT_DIR is unset: name the directory holding ludlc_platform.h)
endif

ifeq ($(wildcard $(LUDLC_PORT_DIR)/ludlc_platform.h),)
$(error LUDLC_PORT_DIR ($(LUDLC_PORT_DIR)) holds no ludlc_platform.h)
endif

LUDLC_PORT_MK ?= $(LUDLC_PORT_DIR)/ludlc-port.mk

ifeq ($(wildcard $(LUDLC_PORT_MK)),)
$(error LUDLC_PORT_MK ($(LUDLC_PORT_MK)) does not exist)
endif

include $(LUDLC_PORT_MK)

ifneq ($(filter-out $(LUDLC_PORT_DIR)/%.c,$(LUDLC_PORT_SRCS)),)
$(error LUDLC_PORT_SRCS has sources outside LUDLC_PORT_DIR ($(LUDLC_PORT_DIR)))
endif

include $(LUDLC_LIB_DIR)/ludlc-core.mk

LUDLC_SRCS := $(LUDLC_CORE_SRCS) $(LUDLC_PORT_SRCS)

# The port's directory comes first: the core includes ludlc_platform.h,
# ludlc_platform_args.h and ludlc_logger.h by those names, and the port
# provides them for this target.
LUDLC_INCLUDES := \
	-I$(LUDLC_PORT_DIR) \
	-I$(LUDLC_LIB_DIR)/include \
	-I$(LUDLC_DIR)/src/include

# These flags also reach the parent's sources, which include the public
# headers and must see the same configuration and type layout.
LUDLC_CPPFLAGS := \
	$(LUDLC_INCLUDES) \
	$(LUDLC_VERSION_CFLAGS) \
	$(LUDLC_CONFIG)
CFLAGS += $(LUDLC_CPPFLAGS)

LUDLC_BUILD_DIR ?= $(or $(O),.)/ludlc

ifeq ($(LUDLC_BUILD_DIR),)
$(error LUDLC_BUILD_DIR is unset: name the LuDLC object directory)
endif

LUDLC_CORE_OBJS := \
	$(patsubst $(LUDLC_LIB_DIR)/%.c,$(LUDLC_BUILD_DIR)/core/%.o, \
		$(LUDLC_CORE_SRCS))
LUDLC_PORT_OBJS := \
	$(patsubst $(LUDLC_PORT_DIR)/%.c,$(LUDLC_BUILD_DIR)/platform/%.o, \
		$(LUDLC_PORT_SRCS))
LUDLC_OBJS := $(LUDLC_CORE_OBJS) $(LUDLC_PORT_OBJS)

$(LUDLC_BUILD_DIR)/core/%.o: $(LUDLC_LIB_DIR)/%.c
	mkdir -p $(dir $@)
	$(CC) -c $(CFLAGS) $(LUDLC_CORE_CFLAGS) -MD -o $@ $<

$(LUDLC_BUILD_DIR)/platform/%.o: $(LUDLC_PORT_DIR)/%.c
	mkdir -p $(dir $@)
	$(CC) -c $(CFLAGS) -MD -o $@ $<
