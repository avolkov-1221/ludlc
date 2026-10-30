/* SPDX-License-Identifier: (Apache-2.0 OR GPL-2.0-only) */
/**
 * @file ludlc_module_smoke/include/ludlc_app_csum.h
 *
 * @brief The checksum of the smoke test built with CONFIG_LUDLC_SINGLE_CSUM.
 *
 * @copyright
 * Copyright (C) 2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
 *
 * @details
 * CRC-16/KERMIT in software, both ways: seeded with zero and sent as
 * computed, so an intact frame leaves zero.
 */

#ifndef __LUDLC_APP_CSUM_H__
#define __LUDLC_APP_CSUM_H__

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include <zephyr/sys/crc.h>
#include <zephyr/toolchain.h>

#include <ludlc_types.h>

static ALWAYS_INLINE ludlc_csum_t ludlc_platform_csum_tx_init(void)
{
	return 0;
}

static ALWAYS_INLINE ludlc_csum_t
ludlc_platform_csum_tx(ludlc_csum_t csum, const uint8_t *data, size_t len)
{
	return crc16_ccitt((uint16_t)csum, data, len);
}

static ALWAYS_INLINE ludlc_csum_t
ludlc_platform_csum_tx_final(ludlc_csum_t csum)
{
	return csum;
}

static ALWAYS_INLINE ludlc_csum_t ludlc_platform_csum_rx_init(void)
{
	return 0;
}

static ALWAYS_INLINE ludlc_csum_t
ludlc_platform_csum_rx(ludlc_csum_t csum, const uint8_t *data, size_t len)
{
	return crc16_ccitt((uint16_t)csum, data, len);
}

static ALWAYS_INLINE bool ludlc_platform_csum_rx_ok(ludlc_csum_t csum)
{
	return csum == 0;
}

#endif /* __LUDLC_APP_CSUM_H__ */
