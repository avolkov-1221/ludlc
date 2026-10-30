// SPDX-License-Identifier: (Apache-2.0 OR GPL-2.0-only)
/**
 * @file ludlc_module_smoke/src/main.c
 *
 * @brief Checks that an application can build against the LuDLC Zephyr module.
 *
 * @copyright
 * Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors
 *
 * @details
 * A build-smoke target: it includes the public header and takes the size of
 * a connection pointer, so it passes once the module and its headers build
 * in an application. With the framings built alone, it runs a frame through
 * the encoder and the decoder instead, so that all their operations link.
 * Like an application, it logs into a module of its own, which the headers
 * must leave alone. Nothing is tested at run time.
 */

#include <errno.h>

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>
#include <zephyr/sys/util.h>

#include <ludlc.h>

#ifndef CONFIG_LUDLC
#include <ludlc_framing.h>
#endif

LOG_MODULE_REGISTER(ludlc_smoke, LOG_LEVEL_INF);

int main(void)
{
#ifdef CONFIG_LUDLC
	ARG_UNUSED(sizeof(struct ludlc_connection *));

	return 0;
#else
	static const uint8_t pkt[] = { 0x01, 0x3f };
	static uint8_t wire[16];
	static uint8_t frame[8];
#if IS_ENABLED(CONFIG_LUDLC_SINGLE_CSUM)
	const struct ludlc_csum *csum = LUDLC_SINGLE_CSUM_ALG;
#else
	const struct ludlc_csum *csum = &ludlc_crc16_x25_pr1;
#endif
	struct ludlc_framing_state *fs = ludlc_framing_create(NULL);
	struct ludlc_stats stats = { 0 };
	bool done = false;
	size_t n = 0;
	size_t size;

	if (!fs) {
		return -ENOMEM;
	}

	ludlc_enc_init(fs);
	ludlc_enc_prep(fs, pkt, sizeof(pkt), NULL, 0, true);
	while (ludlc_enc_busy(fs) && n < sizeof(wire)) {
		n += ludlc_enc_fill(fs, csum, &wire[n], sizeof(wire) - n);
	}

	ludlc_dec_init(fs);
	ludlc_dec_prep(fs, csum, frame, sizeof(frame));
	ludlc_dec_feed(fs, csum, &stats, wire, n, &done);
	size = ludlc_dec_size(fs);

	ludlc_framing_destroy(fs);

	return done && size == sizeof(pkt) ? 0 : -EIO;
#endif
}
