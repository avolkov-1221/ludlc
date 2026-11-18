# SPDX-License-Identifier: (Apache-2.0 OR GPL-2.0-only)
#
# @file CMakeLists.txt
#
# @brief Builds the LuDLC library: the core and the port of the selected
# platform.
#
# @copyright
# Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
#
# @details
# The core's sources come from ludlc-core.cmake and the port's from platform/.
# Every platform but Zephyr makes a static library, a shared one or both;
# Zephyr puts them in the module's Zephyr library when CONFIG_LUDLC is set,
# and only the framings and the checksums with CONFIG_LUDLC_FRAMING alone.

set(CMAKE_C_STANDARD_REQUIRED ON)

# Set the project root directory if it's not already defined.
if(NOT DEFINED LUDLC_TOP_DIR)
  set(LUDLC_TOP_DIR ${CMAKE_SOURCE_DIR})
endif()

if(NOT TARGET_PLATFORM_ZEPHYR)
  option(CONFIG_LUDLC_MT
    "Build LuDLC with multithreading support." OFF)
  option(LUDLC_STATIC_LIBRARY
    "Build LuDLC static library." ON)
  option(LUDLC_SHARED_LIBRARY
    "Build LuDLC shared library." OFF)
  option(CONFIG_LUDLC_SERIAL_CONN
    "Build LuDLC with serial connections support." ON)
## TODO: uncomment when it will be ready
##	option(CONFIG_LUDLC_SPI_CONN
##		"Build LuDLC with SPI connections support." OFF)
##	option(CONFIG_LUDLC_CAN_CONN
##		"Build LuDLC with CAN connections support." OFF)
  option(LUDLC_STATIC_CONN
    "POSIX: allocate serial connections from a fixed pool (no heap)." OFF)
  set(LUDLC_STATIC_CONN_NUM 1 CACHE STRING
    "POSIX: number of static serial connection slots")
  set(CONFIG_LUDLC_STATIC_FRAMING_NUM "" CACHE STRING
    "Framing states preallocated per codec; empty leaves the codec default")
  set(target_libraries ${ludlc_target})
endif()

if(TARGET_PLATFORM_POSIX AND LUDLC_STATIC_CONN)
  if(NOT CONFIG_LUDLC_SERIAL_CONN)
    message(FATAL_ERROR
      "LUDLC_STATIC_CONN requires CONFIG_LUDLC_SERIAL_CONN")
  endif()
  if(LUDLC_STATIC_CONN_NUM LESS 1)
    message(FATAL_ERROR
      "LUDLC_STATIC_CONN_NUM must be at least 1")
  endif()
endif()

add_subdirectory(platform)
add_definitions(${PLATFORM_DEFS})

# The core file list is shared with the make-based ports, so that a port
# outside this tree does not break when the core gains or loses a file.
include(${CMAKE_CURRENT_SOURCE_DIR}/ludlc-core.cmake)

set(LUDLC_SRC
  ${LUDLC_CORE_SRC}
  ${PLATFORM_SRC}
)

set(ludlc_target ludlc)
set(ludlc_target ${ludlc_target} PARENT_SCOPE)

if(LUDLC_BUILD_LIBRARY)
  set(target_libraries ${ludlc_target})

  if(LUDLC_STATIC_LIBRARY)
    set(ludlc_static_target ${ludlc_target})
    if(LUDLC_SHARED_LIBRARY)
      string(APPEND ludlc_static_target "_static")
      list(APPEND target_libraries
        ${ludlc_static_target}
      )
    endif(LUDLC_SHARED_LIBRARY)
  endif(LUDLC_STATIC_LIBRARY)

  target_include_directories(ludlc_includes INTERFACE
    ${CMAKE_CURRENT_SOURCE_DIR}/include
  )

  set(libs "${libs}" ludlc_includes)

  if(LUDLC_STATIC_LIBRARY)
    add_library(${ludlc_static_target} STATIC ${LUDLC_SRC})
    set_target_properties(${ludlc_static_target}
      PROPERTIES OUTPUT_NAME ludlc)
    target_link_libraries(${ludlc_static_target} PUBLIC ${libs})
  endif(LUDLC_STATIC_LIBRARY)

  if(LUDLC_SHARED_LIBRARY)
    # The shared library takes the plain name; a static one built beside it
    # is ludlc_static.
    set(ludlc_lib ${ludlc_target})
    set(CMAKE_LIBRARY_PATH ${CMAKE_CURRENT_BINARY_DIR})
    add_library(${ludlc_lib} SHARED ${LUDLC_SRC})
    set_target_properties(${ludlc_lib} PROPERTIES VERSION
        ${LUDLC_VERSION} SOVERSION 1)
    target_link_libraries(${ludlc_lib} PUBLIC ${libs})
  endif(LUDLC_SHARED_LIBRARY)

  # timer_create / clock_gettime may live in librt on some POSIX systems
  if(TARGET_PLATFORM_POSIX)
    find_library(LUDLC_POSIX_RT_LIB NAMES rt)
    if(LUDLC_POSIX_RT_LIB)
      if(LUDLC_STATIC_LIBRARY)
        target_link_libraries(${ludlc_static_target}
          PRIVATE ${LUDLC_POSIX_RT_LIB})
      endif()
      if(LUDLC_SHARED_LIBRARY)
        target_link_libraries(${ludlc_lib}
          PRIVATE ${LUDLC_POSIX_RT_LIB})
      endif()
    endif()
  endif()

elseif(TARGET_PLATFORM_ZEPHYR)
  zephyr_library()
  # The sources of the library log into the ludlc module; see ludlc_logger.h.
  zephyr_library_compile_definitions(LUDLC_LOG_MODULE=1)
  if(CONFIG_LUDLC_FRAMING)
    if(NOT CONFIG_LUDLC)
      list(REMOVE_ITEM LUDLC_SRC ${CMAKE_CURRENT_SOURCE_DIR}/ludlc.c)
    endif()
    zephyr_library_sources(${LUDLC_SRC})
    zephyr_include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)
  endif()
endif()
