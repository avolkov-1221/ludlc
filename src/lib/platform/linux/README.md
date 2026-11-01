<!-- SPDX-License-Identifier: GPL-2.0-only -->
<!-- Copyright (C) 2025-2026 Andrey VOLKOV <andrey@volkov.fr> & LuDLC Contributors -->
# LuDLC Linux platform

This directory holds the Linux home of the LuDLC core and the transports for
it. It builds three modules.

## Modules

- `ludlc_core` — the protocol and everything Linux-specific it needs
  - `../../ludlc.o`: the transport-agnostic protocol core
  - `ludlc_bus.o`: the LuDLC software bus, the platform API `ludlc.c` calls,
    being locks, timers, TX requests and the helpers a transport uses for a
    system transition, and the module entry point
  - `ludlc_csum.o`: the checksums a link can run
  - `ludlc_cfg.o`: configfs front-end for describing bus devices, built with
    `CONFIG_LUDLC_CONFIG_FS`
  - `ludlc_cfg_port.o`: the configfs port directory every transport shares,
    being what a link is made of rather than what carries it
- `ludlc_serdev` — serial transport built on `serdev`
  - `ludlc_serdev_drv.o`: the driver, matching `ludlc,serdev` from a DT node
    or from ACPI through the generic `PRP0001` device
  - `ludlc_serdev_cfg.o`: the UART's own configfs attributes under
    `/sys/kernel/config/ludlc-serdev`, built with `CONFIG_LUDLC_CONFIG_FS`
- `ludlc_spi_master` — transport for a peer on an SPI bus this system drives
  - `ludlc_spi_master_drv.o`: the driver, matching `ludlc,spi`
  - `ludlc_spi_cfg.o`: the exchange's own configfs attributes under
    `/sys/kernel/config/ludlc-spi`, built the same way

## Bindings

In DT, a link is a node on the bus that carries it:
[`ludlc,serdev.yaml`](ludlc,serdev.yaml) on a UART and
[`ludlc,spi.yaml`](ludlc,spi.yaml) on SPI. Both refer to
[`ludlc,link-common.yaml`](ludlc,link-common.yaml) for what every link has
whatever carries it: the framing, the checksum, the payload size, the channel
tag, and the devices below the link. A Zephyr peer describes its end with
[`ludlc,uart`](../../../../zephyr/dts/bindings/ludlc/ludlc,uart.yaml) or
[`ludlc,spi-peripheral`](../../../../zephyr/dts/bindings/ludlc/ludlc,spi-peripheral.yaml),
which include the same link properties from
[`ludlc,link-common.yaml`](../../../../zephyr/dts/bindings/ludlc/ludlc,link-common.yaml)
in the Zephyr format, so both ends can say the same thing about their link.

A coprocessor whose node has properties of its own puts its compatible ahead
of `ludlc,serdev`, and describes the node in a binding of its own that refers
to [`ludlc,link-common.yaml`](ludlc,link-common.yaml).
[`ludlc,serdev.yaml`](ludlc,serdev.yaml) checks only the nodes that are
`ludlc,serdev` alone.

## Device model

The bus is named `ludlc` and carries a link's logical channels as devices
rather than one device per link. `CONFIG_LUDLC_CONTROL_CHANNEL` belongs to the
protocol and is never a device. Drivers match on compatible strings, wherever
they come from: a DT node, an ACPI one, or a configfs software node.

A channel belongs to one device. That device usually has just the one, named
by its `reg` property, and several where one driver has to speak for a group of
them, none of which it could own alone; firmware then lists them all:

```
	coproc@2 {
		compatible = "vendor,coproc";
		reg = <2 4 7 0x19>;
	};
```

The device is named after the first, and `receive()` and `confirm()` say which
channel a packet belongs to, so a driver owning one can ignore it. A configfs
node takes the same list, comma-separated: `echo 2,4,7,0x19 > reg`.

A link may give the top bits of its channel field to a tag, which the bus
passes through untouched. Set `ludlc,channel-tag-bits` on the node of the
link, or write `channel_tag_bits` in its configfs port directory; both ends
must agree on it, and the channels in `reg` must fit below it. `receive()` and
`confirm()` then get the whole field, from which `ludlc_chan_id()` takes the
channel and `ludlc_chan_tag()` the tag. A driver builds the field it sends
with `ludlc_chan_make()`, and a reply sent on the field it received keeps the
tag.

The peer may announce its capabilities in the handshake, in a layout the two
ends agree on. The bus keeps what it announced and a driver copies it out with
`ludlc_device_peer_caps()`. The handshake comes before the link is up, so a
device the link enumerates can read them from its `probe()`.

A driver receives its traffic from `receive()` and `confirm()` once `probe()`
returns. A `probe()` that needs a reply from the peer before it can finish
calls `ludlc_device_listen()` to start dispatch early, and
`ludlc_device_unlisten()` if it then has to fail. The bus does the same either
side of `remove()`, so a driver is never called into after it has gone. A
`remove()` that still has something to say to the peer calls
`ludlc_device_listen()` first, and `ludlc_device_unlisten()` before it frees
what its callbacks use.

A driver is probed once for each session with the peer. When the peer goes
away and comes back it may have restarted, so the drivers of the devices the
link enumerates are unbound when the session ends, and every driver that has
not met the new peer is probed again. The devices themselves stay until the
link is destroyed, as a USB device stays across a reset: a consumer that the
driver core linked to one of them from the firmware is unbound and probed
again with it. Devices that a driver created for the firmware nodes below its
own device are removed with that device.

## Data path

- RX: the decoder feeds whole packets to `ludlc_receive()`.
- TX: `ludlc_get_packet_to_send()` hands over one frame at a time, driven by
  `write_wakeup` and a workqueue rather than a TX kthread.
- A negative return means the core has nothing to send and the session is
  over, which is how a link reports that its goodbye has just left. The
  transport sends nothing after it.

## Leaving the link

On suspend the link says goodbye rather than leaving the peer to time out.
`ludlc_conn_send_disconnect()` sends `LUDLC_CTRL_DISCONNECT` as an unnumbered
packet, so it goes out ahead of anything queued and needs no room in the
window, and the transport then runs the TX round and gives the port a bounded
time to take it. A link carrying a wakeup-capable device is left alone, that
device and the peer having their own arrangement.

The core takes the link down itself once the frame has drained, so the
transport does not inspect the frames it sends to work out when a session has
ended.

An unbind leaves the peer to its watchdog, which is all it would have had
before the link existed.

## System transitions

`prepare()` and `complete()` bracket the whole transition and stop the bus
from following its link, so that no device is added or removed while the
driver core walks them. `suspend()` and `resume()` bracket the suspend itself,
stopping the link timers on the way in so that nothing fires into a suspended
port, and restarting the link on the way out.

## Kernel-style choices

- Uses the in-kernel CRC helpers (`crc_ccitt_byte`, `crc16_byte`, `crc32_le`)
  instead of local lookup tables.
- Reuses kernel timer, workqueue, and device/bus APIs instead of custom logic.
- Keeps policy minimal in transport; protocol state machine remains in
  `ludlc.c`.

## Integration notes

- Integrate this directory's `Kconfig` and `Makefile` into your kernel tree.
- Ensure `ludlc.c` and the public/private LuDLC headers are built with
  `CONFIG_LUDLC_CORE` (same module or built-in object group).
- A kernel configured with this `Kconfig` decides every option below from its
  `.config`, and one it leaves unset is off. The defaults in `ludlc.mk` and
  the `Makefile` only stand in for a kernel that knows nothing of LuDLC, which
  only an out-of-tree build meets.
- Enable `CONFIG_LUDLC_SERDEV` for a link over a UART, `CONFIG_LUDLC_SPI_MASTER`
  for one over an SPI bus this system drives.
- `CONFIG_LUDLC_CRC_CCITT_PR0`, `CONFIG_LUDLC_CRC_X25_PR1`,
  `CONFIG_LUDLC_CRC_CRC16_PR0` and `CONFIG_LUDLC_CRC_CRC32_PR0` pick the
  checksums built into the core, for firmware, configfs or `crc=` to name.
  All four are on by default, each with its kernel CRC library; turn all but
  one off for a core running a single checksum. Out of tree they are `y` or
  `n`, in the `Makefile` or on the make command line, and each is on where the
  kernel has its library.
- `CONFIG_LUDLC_CRC_DFLT` names the checksum a link runs when neither the
  `crc=` module parameter, firmware nor configfs names one: `none` or one of
  those built, by default the first one built. Both ends of a link must agree
  on it. It belongs to the core rather than to a transport, every transport
  choosing one the same way.
- `CONFIG_LUDLC_NO_CSUM` builds without any checksum code, for links whose
  transport checks the frames itself. No link then sends a checksum: the
  checksum options, the `crc=` parameter and the configfs `csum` attributes
  are gone, and a firmware `ludlc,csum` other than `none` refuses the link.
  Out of tree it is `y` or `n`, in `ludlc.mk` or on the make command line, and
  a module built against LuDLC must be given the same one, as it decides the
  shape of the link arguments.
- `CONFIG_LUDLC_FRAMING_HDLC`, `CONFIG_LUDLC_FRAMING_COBS` and
  `CONFIG_LUDLC_FRAMING_RAW` pick the framings built into the core, all three
  by default and at least one always. The serdev transport needs HDLC or COBS,
  the SPI transport RAW. Out of tree they are `y` or `n`, in `ludlc.mk` or on
  the make command line, and a module built against LuDLC must be given the
  same ones, as they decide the shape of the framing state.
- `CONFIG_LUDLC_CONFIG_FS` builds the configfs front-end of the core and of
  every transport. It is on by default wherever the kernel has configfs; turn
  it off to take links from firmware and module parameters only. Out of tree
  it is `y` or `n`, in the `Makefile` or on the make command line.

## What both ends have to agree on

A link is a conversation, so a few of its properties describe the network
rather than either driver, and are set the same way: a firmware property, a
configfs attribute, or a module parameter for the whole system. Getting one
wrong gives a link on which nothing ever arrives.

| | Checksum | Framing | Payload size |
| --- | --- | --- | --- |
| firmware | `ludlc,csum = "crc16-pr0"` | `ludlc,framing = "cobs"` | `ludlc,max-payload = <32>` |
| configfs | `csum`, with `csum_available` | `framing`, with `framing_available` | `max_payload`, with `max_payload_available` |
| parameter | `ludlc_core.crc=` | `<transport>.framing=` | `<transport>.max_payload=` |
| default | `CONFIG_LUDLC_CRC_DFLT` | `hdlc`, `raw` over SPI | `CONFIG_LUDLC_MAX_PAYLOAD_SIZE` |

Where a checksum is chosen by name, `none` is also accepted, for a link that
runs no checksum: none is computed, sent or checked, so the peer must be set
the same way. `ludlc_core.crc=none`, or `CONFIG_LUDLC_CRC_DFLT="none"` at
build time, makes that the default of every link.

There are three. `cobs` stuffs the frame so that no zero occurs within it and
ends it with one, which costs one octet per frame and one per 254 whatever the
frame holds. `hdlc` delimits a frame with a start octet and escapes that octet
and the escape wherever they occur in it; it suits an octet arriving at a time
and costs an extra octet per reserved value in the frame, which on unlucky data
is every one of them. `raw` sends the frame as it stands and costs nothing at
all, leaving the transport to say where it ends.

The serdev transport carries the two that delimit themselves: a port hands over
a stream of octets and has nothing to say about where a frame stops, so it
defaults to `hdlc` and leaves `cobs` for a peer that speaks it. The SPI
transport announces a frame's length before sending it and pads the rest of the
transfer, which is delimiting enough, so it defaults to `raw` and pays nothing
for framing; `cobs` is there for a peer that only speaks it. `hdlc` it cannot
carry at all, escaping being unmeasurable until it is done. Each driver takes
its framing the same three ways and refuses, in all of them, one its wire
cannot carry; `framing_available` in a port directory lists what is left.

Both ends must also agree on the frame size, since that is what an SPI
announcement is checked against, and on the tag in the channel field, which
comes from firmware or configfs only; see the device model above.

## Describing a link without firmware

Where firmware describes the port but not the LuDLC link on it, or leaves the
port disabled for user space to claim, a link is described under configfs
instead. Both transports register the same tree, `ludlc-serdev` and
`ludlc-spi`, differing only in the settings of their own wire:

```
	/sys/kernel/config/ludlc-serdev/serial0-0/
		baudrate parity flow_control        the UART
		csum framing max_payload            the link
		channel_tag_bits
		live                                open it
		ludlc/<dev>/                        what the link carries

	/sys/kernel/config/ludlc-spi/spi0.0/
		turnaround_us poll_interval_ms      the exchange
		csum framing max_payload            as above
		channel_tag_bits live ludlc/
```

A directory must be named after the device it describes, as `dev_name()` shows
it, and its settings are picked up when that device probes. An attribute never
written reads back empty and changes nothing, so a port created only to reach
its `ludlc/` subdirectory leaves a firmware-described device alone.

Writing `live` is the only way to open a link on a port firmware left
unavailable, and a way to reopen one it does describe with different settings.
An SPI peripheral is not created here: a system that describes one well enough
for the SPI core to register it has already said where it sits on the bus and
how fast; what it has no way of saying is that LuDLC runs over it.

## How large a payload

A per-link setting, like the checksum, and fixed once the link is open. A link
takes it from firmware (`ludlc,max-payload`), from configfs (`max_payload`),
or from the `max_payload` module parameter, in that order of precedence;
unset, it carries `CONFIG_LUDLC_MAX_PAYLOAD_SIZE`, the most this build allows.

The frame is the transport's business: it adds the header and the checksum to
the payload. `LUDLC_FRAME_BUF_SIZE` sizes the receive buffers, and covers the
widest checksum this build computes, since a buffer is sized where the driver
is compiled and a checksum is named where a link is opened:

| | Per link | Sized by |
| --- | --- | --- |
| `ludlc_serdev` | one RX frame, one TX frame, one TX fifo | `LUDLC_COBS_FRAME_MAX` |
| `ludlc_spi_master` | one RX frame, one TX frame | the same |

So raising the ceiling, which `CONFIG_LUDLC_MAX_PAYLOAD_SIZE` does, costs
memory on every link whether it uses it or not, while lowering a single link's
`max_payload` only limits what that link puts on the wire. `max_payload` is
what `ludlc_conn_max_payload()` returns and what `ludlc_enqueue_data()`
enforces. The transport adds a header and this link's checksum to get the
frame, so a link on a narrow checksum, or on none at all, keeps the octets a
wider one would have spent.

A peripheral has the same buffers on far less memory, and it is the smaller end
that settles what a link can carry.

## The other end of an SPI link

`ludlc_spi_master` drives the bus; something has to answer on it. The wire
format is neither end's to define and lives in
[`ludlc_spi_proto.h`](../../include/ludlc_spi_proto.h), shared with the
peripheral so that an announcement built by one and read by the other cannot
drift.

The peripheral in this repository is the Zephyr transport in
[`ludlc_spi_slave.h`](../../../include/ludlc_spi_slave.h), which the echo
sample runs on a Nucleo G0B1RE. Its board overlay documents the wiring.
