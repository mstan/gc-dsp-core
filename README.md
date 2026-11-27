# gc-dsp-core

Current licensing and the grant for existing owner contributions are documented in [LICENSE-SCOPE.md](LICENSE-SCOPE.md).

Shared GameCube/Wii DSP low-level interpreter and static AOT support, extracted
without source changes from `mstan/gcnllr` commit
`f07bfb9515082a964c36a4bbafb095dbb2d584b7`, directory
`third_party/lle/runtime/dsp_lle`.

Consumers add this directory with CMake and link `gcn_dsp_lle`. The existing C
API, DMA binding and build-selected AOT catalog remain unchanged. The initial
host binding covers GameCube MEM1 and ARAM; Wii-specific memory binding remains
consumer integration work and is not established by this extraction.

Imported Dolphin sources retain GPL-2.0-or-later notices; integration code is
GPL-3.0-or-later. See LICENSE and UPSTREAM.md. Firmware and generated microcode
catalogs are private consumer inputs and are never part of this package.

Consumers retain the exercised DSP tests and compare AOT behavior with the
functioning LLE reference before accepting new execution paths.

`native/CMakeLists.txt` provides the extracted `gcnllr_add_native_dsp` engine
contract from gcnllr c055532. HLE requires consumer-supplied pinned donor targets
and `GC_DSP_DONOR_HOST_DIR`; AOT requires a local generated catalog. The explicit
`interpreter-development` provider assists discovery and cannot qualify static
execution. These sources retain their imported licenses. Engine extraction does
not itself establish Wii DMA, audio or native execution compatibility.

Player AOT builds keep the interpreter linked. A catalog miss executes there,
increments the interpreter/miss counters and appears in the exit summary.
`GC_DSP_QA_STOP_ON_MISS=ON` explicitly selects the coverage QA product; only that
product stops on a miss. HLE remains the engine's normal provider selection.

The HLE adapter accepts the engine configuration's console and MEM2 bank. Its
build-derived donor bridge preserves the existing GameCube creator and passes
explicit Wii selection to DSPHLE. Host spans are bounded to the selected physical
memory bank and use the consumer's observation/write callbacks. Unrecognized
microcode is rejected instead of selecting a generic audio implementation.
Unknown HLE microcodes increment the process-lifetime
`gcn_dsp_engine_unsupported_hle_tasks()` counter and stop with a named message.
There is no original-firmware handover linked into this HLE provider. The
separate LLE/AOT build keeps its instruction coverage counters and returns zero
for this HLE-only query; the existing stats structure and ABI are unchanged.
Wii accelerator samples use MEM1/MEM2 rather than GameCube ARAM; explicit reads
do not publish writes. Supplied coefficient-ROM bytes feed the donor's polyphase
resampler directly, avoiding a silent change to linear interpolation.
An absent caller coefficient buffer deliberately selects the existing linear
resampler without searching ambient filesystem paths. This resource-free HLE
profile needs separate audio qualification. The LLE engines still require both
original DSP ROM and coefficient data.
Consumers must qualify the actual task protocol, interrupts and PCM against
their separate LLE build; ROM-mail and memory-bank unit checks alone do not
establish title compatibility.

HLE snapshot upload descriptors serialize each semantic field. The donor
aggregate contains ABI padding after the IRAM start PC; copying that padding
made equal fresh engines produce different state hashes. The explicit
`gcn_dsp_hle_state_fields_test` target exercises the actual adapted serializer
with poisoned padding, all upload fields and restore. State files remain
build-specific; no older-format migration is provided.

## Used by

Public repositories that pin this core as a submodule today:

- [gc-wii-core](https://github.com/mstan/gc-wii-core) — shared GameCube/Wii machine services core

---

<p align="center">
  <sub><b>R.A.I.D. — Retro AI Development</b> · a Discord for AI-assisted retro reverse-engineering, decomp &amp; recomp</sub>
</p>

<p align="center">
  <a href="https://discord.gg/Ad9BwSzctP"><img src=".github/raid-discord.png" alt="Join the Retro AI Development (R.A.I.D.) Discord" width="200"></a>
</p>
